// LD mode handler (LegenDoom 3.0 x BD22 VR). Moved in from ldl_patch (LD_BD22VR_Patch) on 2026-11-06 and rebuilt:
//  1. Replacements: LegenDoom replaces 56 classes; CheckReplacement hands each back to the class it had before
//     LegenDoom (tables.zs, measured on the rig), not final, so a skill's ReplaceActor still applies.
//  2. LegenDoom's own weapons that reach a player leave (their tokens stay); unlock tokens for BD22 guns owned.
//  3. THE EFFECT REGISTRY: one RSLD_Effect per RSLD_Fx_<Name> class (core.zs), found with AllClasses.
//  4. THE SHOT CONTEXT: a trigger pull = every shot event of one hand in one tic, seen from WorldHitscanPreFired
//     (pellets), WorldThingSpawned (missiles, melee strikes); never from ammo diffs. Damage is matched to its pull by
//     the inflictor (missiles, rounds, strikes are tagged) or by the tic.
//  5. Drops (pickup.zs), death spots, Bossfight-only drops, the drop-legendary menu action, the rig probe, HUD name.
// Everything returns at once when LegenDoom is not loaded (ldOn false): BD22 VR alone is unchanged.
// PER WEAPON (owner 2026-12-07: "every gun can carry a legendoom effect, no shared bullshit like now"): every gun has its
// own legendary record (pickup.zs RSLD_GunBind); each hand fires with its own gun's record (FxFor), and LegenDoom's nine
// slot places only mirror the guns in hand (SyncLegends / Project). The public calls other files use are in
// l1_legend.zs (RSLD_Legend): read a gun's or a hand's legendary, set or clear one.

class RSLD_Handler : EventHandler
{
	bool ldOn;

	// ---- registry
	Array<RSLD_Effect> fx;
	Map<String, double> numVal;
	Map<String, String> numSrcs;
	Array<String> numMissing;

	// ---- families
	Array<class<Weapon> > famCls;
	Array<int> famSlot;

	// ---- per player x slot: what LegenDoom's nine places hold for us (2026-12-07: from the per-gun records, every tic;
	// the hands over the mirrored ones, the main hand last so it wins its slot). LegenDoom's own unbound tokens are given
	// to a gun every 17 tics (Migrate).
	string slotEff[MAXPLAYERS * 9];
	int slotRar[MAXPLAYERS * 9];
	RSLD_Effect slotFx[MAXPLAYERS * 9];
	int slotCacheTic[MAXPLAYERS];
	bool probeOn[MAXPLAYERS * 9];	// rig probe only: the probe forced a legendary on this slot's gun (DualWieldGate leaves it)
	int holdSlot[MAXPLAYERS * 9];	// a legendary just picked up stays in LegenDoom's place this long (its pickup screen)

	// ---- shots (index pn * 2 + hand)
	RSLD_Shot cur[MAXPLAYERS * 2];
	RSLD_Shot none[MAXPLAYERS];
	Array<Actor> noFxA;	// 2.0.5n: the player's own strikes and missiles that no legendary fired (NoFx / IsNoFx)
	int lastPullTic[MAXPLAYERS * 2];
	int heldSince[MAXPLAYERS * 2];
	Weapon heldW[MAXPLAYERS * 2];
	int snapMag[MAXPLAYERS * 2], snapRes[MAXPLAYERS * 2];
	Weapon snapW[MAXPLAYERS * 2];
	int prevMag[MAXPLAYERS * 2], prevRes[MAXPLAYERS * 2];	// the snapshot one tic earlier (round 2: the rocket
	Weapon prevW[MAXPLAYERS * 2];							// launcher takes its round a tic before the rocket: rig r2_rlamm)
	int pulls;
	Array<RSLD_Shot> pend;
	Array<Actor> tagA;
	Array<RSLD_Shot> tagS;
	Array<RSLD_PelletRec> tagR;
	Array<RSLD_Shot> open;		// pulls whose OnPullEnd has not run
	RSLD_PelletRec pendRec[MAXPLAYERS];	// the pellet whose trace is running now (hitscan mode)
	Array<RSLD_PelletRec> roundQ;		// True Bullets: pellets waiting for their round (spawned in pellet order)
	RSLD_Shot deliv;
	RSLD_PelletRec delivRec;
	int delivTic;
	int delivNoneTic;	// 2.0.5n: the tic a True Bullets round with no legendary last delivered its hitscan
	bool refiring;
	RSLD_Pellet pel, pelX;		// pelX: FirePellet / FireRail's own (NEEDS_C 3: never the pellet OnPellet holds)
	RSLD_PelletRec railRec;
	bool railPuff;
	Vector3 railAt;
	RSLD_Hit hit;
	RSLD_Held held;
	bool inDamage;
	double scaleCarry[MAXPLAYERS];	// 3.0.5.1: what each player's legendary colour bonus left after its last hit (ld_scale.zs)
	Array<Actor> probeTargets;	// rig probe: monsters spawned by rsld_target
	RSLD_G3Reg g3reg;			// round 3: G3/G4 riders' registry (g3_core.zs RSLD_G3.Reg)

	// ---- replacements, drops
	bool inRepl;
	Array<string> rcFrom;
	Array<class<Actor> > rcTo;
	Array<double> deathX, deathY, deathZ;
	Array<int> deathT, deathBF;
	Array<int> deathTier;	// 2.0.4k: the Bossfight's tier the legendary died in (RSQMB_Service "tier"; 1 when it gives none)
	Array<int> deathBoss;	// 2.0.4l: 1 the miniboss itself, 0 one of its boosted legendary thralls
	int dropBoss;
	Array<int> deathDown;	// 2.0.4m: 0, or 1-3 the DOWN bar's step a DOWN target died in
	int dropDown;
	int dropTier;		// the tier of the death DropFromBossfight matched last
	int bfTier;		// the last tier a dying Bossfight monster reported
	vector3 spot;

	// ---- monster groups (class -> bit mask, computed once per class)
	Array<class<Actor> > grpCls;
	Array<int> grpMask;
	static const string GroupNames[] = { "Exorcist", "Extinguishing", "Wrangler", "Antiair", "Scrapper", "Blessed", "Heroic", "DemonSlayer" };

	// ================================================================ registry
	override void OnRegister()
	{
		SetOrder(-1000);	// sees every shot event BEFORE RSQ_Muzzle / Recoil / Flash / PlayerRounds (they may cancel it)
		ldOn = RSLD.On();
		if (!ldOn) return;
		for (int i = 0; i < RSLD_Data.Family.Size(); i++)
		{
			Array<string> p; RSLD_Data.Family[i].Split(p, "|");
			class<Weapon> c = p[1];
			if (c) { famCls.Push(c); famSlot.Push(p[0].ToInt()); }
		}
		for (int i = 0; i < AllClasses.Size(); i++)
		{
			class<RSLD_NumberTable> nt = (class<RSLD_NumberTable>)(AllClasses[i]);
			if (nt && nt != "RSLD_NumberTable")
			{
				let t = RSLD_NumberTable(new(nt));
				for (int r = 0; r < t.Count(); r++)
				{
					Array<string> f; t.Row(r).Split(f, "|");
					if (f.Size() < 4) continue;
					string k = f[0] .. "." .. f[1];
					numVal.Insert(k, f[2].ToDouble());
					numSrcs.Insert(k, f[3]);
				}
			}
			class<RSLD_Effect> ec = (class<RSLD_Effect>)(AllClasses[i]);
			if (!ec || ec == "RSLD_Effect") continue;
			string cn = ec.GetClassName();
			if (cn.Left(8) != "RSLD_Fx_") continue;
			string en = cn.Mid(8);
			bool known = false;
			for (int s = 0; s < 9 && !known; s++) { class<Inventory> tk = "LD" .. RSLD_Data.Slots[s] .. "Effect_" .. en; if (tk) known = true; }
			if (!known && RSLD_NewFx.IsNew(en)) known = true;	// L3: BD22 VR's own effect, no LegenDoom token (new_fx.zs)
			if (!known) { Console.Printf("RSLD: %s is not a LegenDoom effect name (no LD<Slot>Effect_%s token): ignored", cn, en); continue; }
			bool dup = false;
			for (int k = 0; k < fx.Size(); k++) if (fx[k].name ~== en) dup = true;
			if (dup) { Console.Printf("RSLD: two classes for effect %s: %s ignored", en, cn); continue; }
			let e = RSLD_Effect(new(ec));
			e.name = en; e.h = self;
			e.Init();
			fx.Push(e);
		}
		pel = new("RSLD_Pellet");
		pelX = new("RSLD_Pellet");
		hit = new("RSLD_Hit");
		held = new("RSLD_Held");
		for (int i = 0; i < MAXPLAYERS; i++) slotCacheTic[i] = -1000;
		if (RSLD.Debug()) Console.Printf("RSLD: LD mode on: %d effects registered, %d numbers", fx.Size(), numVal.CountUsed());
	}

	// owner 2026-11-06 round 2: LegenDoom's own visuals come with its effects, but NO quakes or anything that moves the VR
	// camera. Every LegenDoom A_Quake is behind its own option LD_quakes (decorate/*.dec: each QuakeTime state starts
	// A_JumpIf(CallACS("LD_quakes") == 0, ...); source/LEGENDVAR.acs:94 reads CVARINFO's server bool LD_quakes): the LD
	// mode turns it off on every map.
	override void WorldLoaded(WorldEvent e)
	{
		if (!ldOn) return;
		cvar q = cvar.FindCvar("LD_quakes");
		if (q && q.GetBool())
		{
			q.SetBool(false);
			Console.Printf("RSLD: LegenDoom's LD_quakes turned off (no camera quakes in VR)");
		}
	}

	RSLD_Effect FindFx(string n)
	{
		if (n == "") return null;
		for (int i = 0; i < fx.Size(); i++) if (fx[i].name ~== n) return fx[i];
		return null;
	}

	double Num(string eff, string key)
	{
		string k = eff .. "." .. key;
		if (numVal.CheckKey(k)) return numVal.Get(k);
		if (numMissing.Find(k) == numMissing.Size()) { numMissing.Push(k); Console.Printf("RSLD missing number %s", k); }
		return 0;
	}

	string NumSrc(string eff, string key)
	{
		string k = eff .. "." .. key;
		return numSrcs.CheckKey(k) ? numSrcs.Get(k) : "";
	}

	// ================================================================ families and slots
	// LegenDoom's slot of a BD22 / BD22 VR gun's group (RSLD_Data.Family), legendary or not; -1 for any other weapon
	clearscope static int FamSlotOf(Weapon w)
	{
		if (!w) return -1;
		class<Actor> c = w.GetClass();
		string cn = c.GetClassName();
		if (cn.Left(8) == "RSQ_Off_") c = (class<Actor>)(c.GetParentClass());	// an off-hand copy is a subclass of its gun (DECORATE.rsqdual)
		for (int i = 0; i < RSLD_Data.Family.Size(); i++)
		{
			string f = RSLD_Data.Family[i];
			int bar = f.IndexOf("|");
			if (c.GetClassName() == f.Mid(bar + 1)) return f.Left(bar).ToInt();
		}
		return -1;
	}
	int GroupSlot(Weapon w)
	{
		if (!w) return -1;
		class<Actor> c = w.GetClass();
		string cn = c.GetClassName();
		if (cn.Left(8) == "RSQ_Off_") c = (class<Actor>)(c.GetParentClass());
		for (int i = 0; i < famCls.Size(); i++) if (famCls[i] == c) return famSlot[i];
		return -1;
	}

	// the LegenDoom slot of a gun that carries a legendary of its own (2026-12-07: its own record, never its group's); -1
	int SlotOf(Weapon w)
	{
		int s = GroupSlot(w);
		return (s >= 0 && RSLD_GunBind.Carries(w, s)) ? s : -1;
	}

	static bool OffOn() { cvar c = cvar.FindCvar("rsld_offhand_legendary"); return !c || c.GetBool(); }

	// what LegenDoom's nine places hold for us (cheap: no inventory walk; every tic)
	void RefreshSlots(int pn, Actor mo)
	{
		for (int s = 0; s < 9; s++) { slotEff[pn * 9 + s] = ""; slotRar[pn * 9 + s] = -1; slotFx[pn * 9 + s] = null; }
		let b = RSLD_GunBind.Get(mo);
		if (!b) return;
		for (int s = 0; s < 9; s++)
		{
			int i = b.gun[s] != 'None' ? b.Find(b.gun[s]) : -1;
			if (i >= 0) PutSlot(pn, s, b.lgEff[i], b.lgRar[i]);
		}
		let p = PlayerPawn(mo);
		if (!p || !p.player) return;
		for (int hand = RSLD.OFF; hand >= RSLD.MAIN; hand--)	// the off hand, then the main hand over it
		{
			if (hand == RSLD.OFF && !OffOn()) continue;
			let w = HandWeapon(p, hand);
			int s = GroupSlot(w);
			int i = s >= 0 ? b.Find(w.GetClassName()) : -1;
			if (i >= 0) PutSlot(pn, s, b.lgEff[i], b.lgRar[i]);
		}
	}
	void PutSlot(int pn, int s, string eff, int rar)
	{
		slotEff[pn * 9 + s] = eff; slotRar[pn * 9 + s] = rar; slotFx[pn * 9 + s] = FindFx(eff);
	}

	// slot s's effect for the player: the gun in hand of that slot (main hand first), else the one LegenDoom's place holds
	string EffName(int pn, int s) { return (s >= 0 && s < 9) ? slotEff[pn * 9 + s] : ""; }

	// THE EFFECT A HAND'S GUN CARRIES: that gun's own record (2026-12-07; two guns of one slot, one in each hand, each fire
	// their own). Q8: rsld_offhand_legendary off, the off hand carries none.
	RSLD_Effect FxFor(int pn, int hand, Weapon w, out int slot)
	{
		slot = SlotOf(w);
		if (slot < 0) return null;
		if (hand == RSLD.OFF && !OffOn()) return null;
		int rar, lvl;
		return FindFx(RSLD_GunBind.EffOf(w, rar, lvl));
	}
	static int RarFor(Weapon w) { int rar, lvl; RSLD_GunBind.EffOf(w, rar, lvl); return rar; }

	static bool OwnsFamily(Actor a, int s)
	{
		for (int i = 0; i < RSLD_Data.Family.Size(); i++)
		{
			Array<string> p; RSLD_Data.Family[i].Split(p, "|");
			if (p[0].ToInt() != s) continue;
			class<Inventory> c = p[1];
			if (c && a.CountInv(c) > 0) return true;
		}
		return false;
	}

	static bool OwnsGun(Actor a, int s, class<Weapon> give)
	{
		if (!give || a.CountInv(give) > 0) return true;
		if (give.GetClassName() == "BrutalRevolver") return false;
		Array<string> l; RSLD_Data.Same[s].Split(l, "|");
		for (int i = 0; i < l.Size(); i++) { class<Inventory> c = l[i]; if (c && a.CountInv(c) > 0) return true; }
		return false;
	}

	static class<Weapon> GiveClassFor(int s, Actor who)
	{
		if (s == 2)	// BD22 VR "Silvergun Replaces Pistol"
		{
			cvar ml = cvar.FindCvar("rsq_moonlight_pistol");
			class<Weapon> m = (class<Weapon>)(RSLD.AC("BrutalRevolver"));
			if (ml && ml.GetBool() && m) return m;
		}
		class<Weapon> c = RSLD_Data.Give[s];
		return c;
	}

	// ================================================================ 1. replacements
	class<Actor> ResolveRepl(string replacee, string ldcls, out bool found)
	{
		found = false;
		for (int i = 0; i < rcFrom.Size(); i++) if (rcFrom[i] ~== replacee) { found = true; return rcTo[i]; }
		for (int i = 0; i < RSLD_Tables.Repl.Size(); i++)
		{
			Array<string> f; RSLD_Tables.Repl[i].Split(f, "|");
			if (!(f[0] ~== replacee) || !(f[1] ~== ldcls)) continue;
			class<Actor> to = FindClassLoose(f[2]);
			if (!to) to = FindClassLoose(f[3]);
			if (to && to.GetClassName() == replacee) to = null;
			found = true;
			rcFrom.Push(replacee); rcTo.Push(to);
			if (RSLD.Debug()) { string tn = replacee; if (to) tn = to.GetClassName(); Console.Printf("RSLD replace: %s was %s under LegenDoom, back to %s", replacee, ldcls, tn); }
			return to;
		}
		return null;
	}

	static class<Actor> FindClassLoose(string n)
	{
		class<Actor> c = n;
		if (c) return c;
		int at = n.IndexOf("@");
		if (at < 0) return null;
		// the walk below, done once a session per name (RSLD_ClassMemo; performance, 2026-11-27)
		let memo = RSLD_ClassMemo(Service.Find("RSLD_ClassMemo"));
		if (memo) { int k = memo.asked.Find(n); if (k < memo.asked.Size()) return memo.found[k]; }
		string base = n.Left(at + 1);
		class<Actor> last;
		for (int i = 0; i < AllActorClasses.Size(); i++)
		{
			string cn = AllActorClasses[i].GetClassName();
			if (cn.Left(base.Length()) ~== base) last = AllActorClasses[i];
		}
		if (memo) { memo.asked.Push(n); memo.found.Push(last); }
		return last;
	}

	override void CheckReplacement(ReplaceEvent e)
	{
		if (!ldOn || !e.Replacement || inRepl) return;
		string rn = e.Replacement.GetClassName();
		if (rn.Left(2) != "LD") return;
		inRepl = true;
		bool found;
		class<Actor> to = ResolveRepl(e.Replacee.GetClassName(), rn, found);
		inRepl = false;
		if (found) e.Replacement = to;
	}

	// ================================================================ 4. shots
	RSLD_Shot NewPull(PlayerPawn mo, int hand, Weapon w, bool melee)
	{
		int pn = mo.PlayerNumber();
		int k = pn * 2 + hand;
		bool firedLastTic = lastPullTic[k] == level.maptime - 1;
		lastPullTic[k] = level.maptime;
		int slot;
		let e = FxFor(pn, hand, w, slot);
		if (!e) { cur[k] = null; return null; }
		let s = new("RSLD_Shot");
		s.mo = mo; s.pn = pn; s.hand = hand; s.weapon = w; s.slot = slot; s.rarity = RarFor(w);
		s.fx = e; s.effName = e.name; s.tic = level.maptime; s.lastTic = s.tic; s.pull = ++pulls; s.melee = melee;
		open.Push(s);
		if (!firedLastTic && prevW[k] == w && snapW[k] == w) { s.preMag = max(prevMag[k], snapMag[k]); s.preRes = max(prevRes[k], snapRes[k]); }
		else if (snapW[k] == w) { s.preMag = snapMag[k]; s.preRes = snapRes[k]; }
		else { s.preMag = MagOf(w); s.preRes = ResOf(w); }
		cur[k] = s;
		pend.Push(s);
		if (RSLD.DebugLevel() > 1) s.Log("pull");
		e.OnPull(s);
		return s;
	}

	// Agent C (NEEDS_C 1): BD22 VR's pump fires its volleys over two tics (Shotgun.dec:479 A 1, :480 B 1, :482 the
	// Tactical third volley at A 0 of T+1), the Revolver too (Revolver.dec:268-271): a shot at T+1 continues the pull
	static bool TwoTicVolley(Weapon w)
	{
		if (!w) return false;
		class<Actor> sg = RSLD.AC("Shot_Gun"), rv = RSLD.AC("Revolver");
		return (sg && w is sg) || (rv && w is rv);
	}

	RSLD_Shot PullOf(PlayerPawn mo, int hand, Weapon w, bool melee)
	{
		int k = mo.PlayerNumber() * 2 + hand;
		let c = cur[k];
		if (lastPullTic[k] == level.maptime && (c == null || c.weapon == w)) return c;
		if (c && c.weapon == w && c.tic == level.maptime - 1 && c.lastTic == c.tic && TwoTicVolley(w))
		{
			c.lastTic = level.maptime;
			lastPullTic[k] = level.maptime;
			return c;
		}
		return NewPull(mo, hand, w, melee);
	}

	static int MagOf(Weapon w) { return (w && w.Ammo2 && w.Ammo2 != w.Ammo1) ? w.Ammo2.Amount : 0; }
	static int ResOf(Weapon w) { return (w && w.Ammo1) ? w.Ammo1.Amount : 0; }

	void Tag(Actor a, RSLD_Shot s, RSLD_PelletRec r = null)
	{
		if (!a || !s) return;
		tagA.Push(a); tagS.Push(s); tagR.Push(r);
		if (r) r.carried = true;
		if (tagA.Size() > 512) { tagA.Delete(0, 128); tagS.Delete(0, 128); tagR.Delete(0, 128); }
	}

	// 2.0.5n (owner 11-24: "Fix it"): a kick, a grenade, or a shot from a hand whose gun has no legendary is marked
	// here when it spawns, so its damage is not handed the main hand's legendary later (FindShot's no-pull context)
	void NoFx(Actor a)
	{
		if (!a) return;
		noFxA.Push(a);
		if (noFxA.Size() > 256) noFxA.Delete(0, 64);
	}

	bool IsNoFx(Actor a)
	{
		if (!a) return false;
		for (int i = noFxA.Size() - 1; i >= 0; i--) if (noFxA[i] == a) return true;
		return false;
	}

	RSLD_PelletRec TagRec(Actor a)
	{
		if (!a) return null;
		for (int i = tagA.Size() - 1; i >= 0; i--) if (tagA[i] == a) return tagR[i];
		return null;
	}

	RSLD_PelletRec NewRec(RSLD_Shot s, RSLD_Pellet from)
	{
		let r = new("RSLD_PelletRec");
		r.s = s;
		let q = new("RSLD_Pellet");
		q.angle = from.angle; q.pitch = from.pitch; q.aimAngle = from.aimAngle; q.aimPitch = from.aimPitch; q.spreadMul = from.spreadMul;
		q.range = from.range; q.damage = from.damage; q.flags = from.flags; q.puff = from.puff; q.damageType = from.damageType;
		q.index = from.index; q.rail = from.rail;
		r.p = q;
		s.recsOpen++; s.recsTotal++;
		// the previous pellet of this player that never raised WorldHitscanFired and is not riding a round: nothing hit
		let old = pendRec[s.pn];
		if (old && !old.ended && !old.carried)
		{
			if (RoundEligible(old)) { old.carried = true; roundQ.Push(old); }
			else EndRec(old, RSLD.RES_NONE, (0, 0, 0));
		}
		pendRec[s.pn] = r;
		return r;
	}

	// playerrounds.zs turns a pellet into a round when True Bullets is on and its range is MISSILERANGE or more
	static bool RoundEligible(RSLD_PelletRec r)
	{
		if (r.p.rail || (r.p.flags & LAF_ISMELEEATTACK) || r.p.range < MISSILERANGE || !r.p.puff) return false;
		cvar c = cvar.FindCvar("sv_rsq_true_bullets");
		return c && c.GetBool();
	}

	// the pellet a new round carries: the oldest one waiting, else the one being fired now
	RSLD_PelletRec RoundRec(int pn)
	{
		for (int i = 0; i < roundQ.Size(); i++)
			if (roundQ[i].s.pn == pn) { let r = roundQ[i]; roundQ.Delete(i); return r; }
		let r = pendRec[pn];
		if (r && !r.ended && !r.carried && RoundEligible(r)) { r.carried = true; return r; }
		return null;
	}

	void EndRec(RSLD_PelletRec r, int res, Vector3 at)
	{
		if (!r || r.ended) return;
		r.ended = true;
		let s = r.s;
		s.recsOpen--;
		if (res == RSLD.RES_WALL && r.thing) res = r.monster ? RSLD.RES_MONSTER : RSLD.RES_THING;
		if (RSLD.DebugLevel() > 1) s.Log(String.Format("pellet %d end: %s at (%.0f %.0f %.0f)", r.p.index, res == 1 ? "monster" : res == 2 ? "thing" : res == 3 ? "wall" : "none", at.x, at.y, at.z));
		if (s.fx) s.fx.OnPelletEnd(s, r.p, res, at, r.thing);
	}

	RSLD_Shot TagOf(Actor a)
	{
		if (!a) return null;
		for (int i = tagA.Size() - 1; i >= 0; i--) if (tagA[i] == a) return tagS[i];
		return null;
	}

	override bool WorldHitscanPreFired(WorldEvent e)
	{
		if (!ldOn || refiring) return false;
		let th = e.Thing;
		if (!th) return false;
		let mo = PlayerPawn(th);
		if (!mo || !mo.player)
		{	// a True Bullets round delivering its hitscan (playerrounds.zs Arrive): its damage belongs to its pull
			let ts = TagOf(th);
			if (ts) { deliv = ts; delivRec = TagRec(th); delivTic = level.maptime; }
			else if (th is "RSQ_PlayerRound") { deliv = null; delivRec = null; delivNoneTic = level.maptime; }	// 2.0.5n: a round from a gun with no legendary
			return false;
		}
		int hand = (e.AttackLineFlags & LAF_ISOFFHAND) ? RSLD.OFF : RSLD.MAIN;
		let w = hand == RSLD.OFF ? mo.player.OffhandWeapon : mo.player.ReadyWeapon;
		bool mel = (e.AttackLineFlags & LAF_ISMELEEATTACK) != 0;
		let s = PullOf(mo, hand, w, mel);
		if (!s) return false;
		if (e.AttackLineFlags & LAF_ABSPOSITION) return false;	// muzzle.zs / playerrounds re-fire of a pellet already seen
		if (!s.aimSet)
		{
			s.aimSet = true; s.aimAngle = mo.angle;
			s.aimPitch = mo.BulletSlope(null, hand == RSLD.OFF ? ALF_ISOFFHAND : 0);	// A_FireBullets' own bslope
		}
		pel.angle = e.AttackAngle; pel.pitch = e.AttackPitch; pel.aimAngle = s.aimAngle; pel.aimPitch = s.aimPitch;
		pel.spreadMul = 1; pel.range = e.AttackDistance; pel.damage = e.Damage; pel.flags = e.AttackLineFlags;
		pel.puff = e.AttackPuffType; pel.damageType = e.DamageType; pel.index = s.pellets; pel.rail = false;
		s.pellets++;
		bool drop = s.fx.OnPellet(s, pel);
		if (drop) { if (RSLD.Debug()) s.Log(String.Format("pellet %d dropped", pel.index)); return true; }	// the text only when it prints (performance, 2026-11-27)
		double na = pel.angle, np = pel.pitch;
		if (pel.spreadMul != 1)
		{
			na = pel.aimAngle + Actor.DeltaAngle(pel.aimAngle, pel.angle) * pel.spreadMul;
			np = pel.aimPitch + (pel.pitch - pel.aimPitch) * pel.spreadMul;
		}
		pel.angle = na; pel.pitch = np;
		let r = NewRec(s, pel);
		if (na == e.AttackAngle && np == e.AttackPitch && pel.damage == e.Damage && pel.puff == e.AttackPuffType && pel.range == e.AttackDistance)
			return false;
		if (RSLD.DebugLevel() > 1 || (RSLD.Debug() && pel.index == 0)) s.Log(String.Format("pellet %d reshaped: angle %.2f -> %.2f pitch %.2f -> %.2f dmg %d -> %d range %.0f", pel.index, e.AttackAngle, na, e.AttackPitch, np, e.Damage, pel.damage, pel.range));
		refiring = true;
		mo.LineAttack(na, pel.range, np, pel.damage, pel.damageType, pel.puff, e.AttackLineFlags, null, e.AttackZ, e.AttackOffsetForward, e.AttackOffsetSide);
		refiring = false;
		s.d2 = Actor.DeltaAngle(s.aimAngle, na);
		return true;
	}

	// the trace that ran (hitscan mode: inside the pellet's own call chain; True Bullets: the round's delivery)
	override void WorldHitscanFired(WorldEvent e)
	{
		if (!ldOn) return;
		let th = e.Thing;
		if (!th) return;
		RSLD_PelletRec r;
		let mo = PlayerPawn(th);
		if (mo && mo.player) { r = pendRec[mo.PlayerNumber()]; if (r && r.carried) r = null; }
		else r = TagRec(th);
		if (!r || r.ended) return;
		EndRec(r, e.Inflictor || r.thing ? RSLD.RES_WALL : RSLD.RES_NONE, e.DamagePosition);
	}

	override void WorldThingDestroyed(WorldEvent e)
	{
		if (!ldOn || !e.Thing || !(e.Thing is "RSQ_PlayerRound")) return;
		let r = TagRec(e.Thing);
		if (r && !r.ended) EndRec(r, RSLD.RES_NONE, e.Thing.pos);	// a round that used up its range / life
	}

	// an extra pellet (RSLD_Shot.FirePellet): it goes through muzzle / rounds / recoil as an ordinary shot event, but
	// not through this handler's pull logic again
	void Refire(RSLD_Shot s, double angle, double pitch, int damage, class<Actor> puff, int flags, double range)
	{
		if (!s || !s.mo) return;
		int f = flags | (s.hand == RSLD.OFF ? LAF_ISOFFHAND : 0);
		pelX.angle = angle; pelX.pitch = pitch; pelX.aimAngle = s.aimAngle; pelX.aimPitch = s.aimPitch; pelX.spreadMul = 1;
		pelX.range = range; pelX.damage = damage; pelX.flags = f; pelX.puff = puff; pelX.damageType = 'Hitscan'; pelX.index = -1; pelX.rail = false;
		NewRec(s, pelX);
		refiring = true;
		s.mo.LineAttack(angle, range, pitch, damage, 'Hitscan', puff, f);
		refiring = false;
	}

	void FireRail(RSLD_Shot s, double angle, double pitch, int damage, class<Actor> puff, double range, int color1 = -1, int color2 = -1,
		int duration = 0, double sparsity = 1.0, double drift = 1.0)
	{
		if (!s || !s.mo) return;
		if (range <= 0) range = PLAYERMISSILERANGE;	// NEEDS_C 6: RailAttack takes the distance as given (0 = a zero-length rail)
		pelX.angle = angle; pelX.pitch = pitch; pelX.aimAngle = s.aimAngle; pelX.aimPitch = s.aimPitch; pelX.spreadMul = 1;
		pelX.range = range; pelX.damage = damage; pelX.flags = 0; pelX.puff = puff; pelX.damageType = 'Hitscan'; pelX.index = -1; pelX.rail = true;
		let r = NewRec(s, pelX);
		FRailParams q;
		q.damage = damage; q.offset_xy = 0; q.offset_z = 0; q.color1 = color1; q.color2 = color2; q.maxdiff = 0;
		q.flags = RGF_SILENT | (s.hand == RSLD.OFF ? RGF_ISOFFHAND : 0); q.puff = puff;
		q.angleoffset = Actor.DeltaAngle(s.mo.angle, angle); q.pitchoffset = pitch - s.mo.pitch;
		q.distance = range; q.duration = duration; q.sparsity = sparsity; q.drift = drift; q.spawnclass = null; q.SpiralOffset = 270; q.limit = 0;
		refiring = true;
		railRec = r; railPuff = false; railAt = (0, 0, 0);
		s.mo.RailAttack(q);
		refiring = false;
		railRec = null;
		EndRec(r, railPuff ? RSLD.RES_WALL : RSLD.RES_NONE, railAt);	// NEEDS_C 4: no puff = nothing hit; round 2: where it ended
	}

	override void WorldRailgunFired(WorldEvent e)
	{
		if (railRec && e.Thing == railRec.s.mo) { if (e.Inflictor) railPuff = true; railAt = e.DamagePosition; }
	}

	static bool NotAShot(string n)
	{
		n = n.MakeLower();
		static const string words[] = { "case", "casing", "clip", "ammospawn", "flashlight", "alerter", "taunter", "shakeyourass",
			"distantfiresound", "links", "tracer", "smoke", "muzzle", "spark", "shell", "mag", "puff" };
		for (int i = 0; i < words.Size(); i++) if (n.IndexOf(words[i]) >= 0) return true;
		return false;
	}

	// a BD22 helper missile, never a shot (round 2, NEEDS_B v2): its class or any ancestor is named like one (BD22's
	// RocketGlassBreaker is an Alerter), or it carries no damage (Rifle: EmptyBrass at T+1; rocket: RedFlareSpawn,
	// BackblastFlames*, LiquidExplosionEffectSpawner 4 tics later: rig r2_pull0). Helpers never start a pull.
	static bool Helper(Actor a)
	{
		if (!a) return false;
		for (class<Actor> c = a.GetClass(); c && c != "Actor"; c = (class<Actor>)(c.GetParentClass()))
			if (NotAShot(c.GetClassName())) return true;
		return a.GetMissileDamage(0, 1) <= 0;
	}

	static bool IsStrike(Actor a)
	{
		// 2.0.4b (owner 2026-11-07): the VR chainsaw's cut (BD22's SawDamageHorizontal from rsvr/melee.zs) is recorded
		// as rsq/fists.zs records a punch: a melee attack of the hand holding the saw (LegenDoom's Chainsaw slot)
		int rh;
		double rm;
		[rh, rm] = RSQ_Fists.Lookup(a);
		if (rh >= 0) return true;
		for (class<Actor> c = a.GetClass(); c; c = (class<Actor>)(c.GetParentClass()))
		{
			Name n = c.GetClassName();
			if (n == 'MeleeStrike1' || n == 'KickAttack') return true;
		}
		string s = a.GetClassName();
		// lane L2 2026-12-07: the VR axe / Dragonslayer blade (rsvr/melee.zs Strike launches BD22's AxeAttack /
		// AxeAttackNoDecal / DSAttack / DSAttack2 where the blade meets the body) is a melee attack of the Fists slot's
		// guns (data.zs Family "0|BrutalAxe", "0|DSweap"): without this the fists' effects never saw it (rig alt_0)
		return s.IndexOf("MeleeStrike") >= 0 || s.IndexOf("KickAttack") >= 0 || s.IndexOf("AxeAttack") >= 0 || s.Left(8) == "DSAttack";
	}

	// which controller a player's projectile came from (nearest)
	static int HandOf(PlayerPawn mo, Actor a)
	{
		if (!mo.OverrideAttackPosDir || !mo.player.OffhandWeapon) return RSLD.MAIN;
		double dm = (a.pos - mo.AttackPos).Length(), dof = (a.pos - mo.OffhandPos).Length();
		return dof < dm ? RSLD.OFF : RSLD.MAIN;
	}

	// owner, round 4: "fist legendaries: both fists (the off hand's free fist too)". A punch thrown with an arm comes from
	// the hand rsq/fists.zs recorded for it (the nearest controller for any other strike); the off hand's free fist
	// (RSQ_Hands) stands for BD22's fists weapon (Melee_Attacks, LegenDoom's Fists slot) in that hand.
	static int StrikeHand(PlayerPawn mo, Actor a)
	{
		int rh;
		double mps;
		[rh, mps] = RSQ_Fists.Lookup(a);
		return rh >= 0 ? rh : HandOf(mo, a);
	}
	static Weapon FistsOf(PlayerPawn mo)
	{
		class<Inventory> c = RSLD.IC("Melee_Attacks");
		return c ? Weapon(mo.FindInventory(c)) : null;
	}
	// the weapon a hand holds for the LD mode: the off hand's free fist is the fists weapon (strike: any RSQ_Hands punch)
	static Weapon HandWeapon(PlayerPawn mo, int hand, bool strike = false)
	{
		if (!mo || !mo.player) return null;
		let w = hand == RSLD.OFF ? mo.player.OffhandWeapon : mo.player.ReadyWeapon;
		if (hand == RSLD.OFF && w is "RSQ_Hands" && (strike || RSQ_Hands.OffFist(mo)))
		{
			let f = FistsOf(mo);
			if (f) w = f;
		}
		return w;
	}

	override void WorldThingSpawned(WorldEvent e)
	{
		if (!ldOn) return;
		let a = e.Thing;
		if (!a) return;
		let it = Inventory(a);
		if (it)
		{
			if (it.Owner) return;
			string n = it.GetClassName();
			if (n.Left(2) != "LD" || n.IndexOf("Legendary") < 0) return;
			for (int s = 0; s < 9; s++)
			{
				string pa = "LD" .. RSLD_Data.Slots[s] .. "PickupLegendary";
				string pb = "LD" .. RSLD_Data.Slots[s] .. "PickupDroppedLegendary";
				if (n ~== pa || n ~== pb) { RSLD_Converter.Watch(it, s, n ~== pb); return; }
			}
			return;
		}
		string an = a.GetClassName();
		bool ld = an.Left(2) == "LD";	// asked once a spawn, not three times (performance, 2026-11-27)
		if (ld) RSLD_LDSounds.Spawned(a);	// round 3: LegenDoom's aura generators (ldsounds.zs)
		else if (!a.bMISSILE && g3reg && (g3reg.catchS || level.maptime <= g3reg.flashMuteUntil)) g3reg.SpraySpawned(a);	// round 3: rays of ours / muted (g3_core.zs)
		if (ld && !a.bMISSILE && RSLD_StartVisuals.Check(a)) return;
		if (a is "RSQ_PlayerRound")	// a True Bullets round: it carries the oldest pellet still waiting for one
		{
			let ro = PlayerPawn(a.target);
			for (int pn = 0; pn < MAXPLAYERS; pn++)
			{
				if (!playeringame[pn] || (ro && players[pn].mo != ro)) continue;
				let r = RoundRec(pn);
				if (r) { Tag(a, r.s, r); return; }
			}
			return;
		}
		if (!a.bMISSILE || !a.target) return;
		let mo = PlayerPawn(a.target);
		if (!mo || !mo.player) return;
		string cn = an;
		if (ld) return;	// LegenDoom's own effect actors
		int hand = HandOf(mo, a);
		let w = hand == RSLD.OFF ? mo.player.OffhandWeapon : mo.player.ReadyWeapon;
		if (TagOf(a)) return;	// already met at its first hit (FindShot)
		if (IsStrike(a))
		{
			hand = StrikeHand(mo, a);
			w = HandWeapon(mo, hand, true);
			int sl = SlotOf(w);
			if (sl != 0 && sl != 1) { NoFx(a); return; }	// a kick / gun bash is not a LegenDoom attack (2.0.5n: and no longer gets the held effect)
			let s = PullOf(mo, hand, w, true);
			if (!s) { NoFx(a); return; }
			Tag(a, s);
			s.fx.OnMelee(s, a);
			return;
		}
		if (Helper(a))
		{
			if (RSLD_G3.HelperSpawned(a, mo)) return;	// round 3: the blast of a projectile a G3/G4 rider rides (g3_core.zs)
			// NEEDS_B 4b: BD22's alert helpers of a pull already under way this tic (Stealth)
			string lc = cn.MakeLower();
			int k = mo.PlayerNumber() * 2 + hand;
			if (RSLD.DebugLevel() > 2) RSLD.Log(String.Format("helper %s (dmg %d): not a shot", cn, a.GetMissileDamage(0, 1)));
			if ((lc.IndexOf("alerter") >= 0 || lc.IndexOf("distantfiresound") >= 0) && lastPullTic[k] == level.maptime && cur[k])
				if (cur[k].fx.OnAlerter(cur[k], a)) { cur[k].Log("alerter " .. cn .. " removed"); a.Destroy(); }
			return;
		}
		let s = PullOf(mo, hand, w, false);
		if (!s) { NoFx(a); return; }	// 2.0.5n: fired by a gun with no legendary
		s.missiles++;
		if (RSLD.DebugLevel() > 1) s.Log(String.Format("missile %s (dmg %d) %.0f from the player", cn, a.GetMissileDamage(0, 1), a.Distance3D(mo)));
		Tag(a, s);
		s.fx.OnMissile(s, a);
	}

	// the pull a damage event belongs to; a no-pull context (s.pull 0) of the main hand's effect otherwise
	RSLD_Shot FindShot(PlayerPawn mo, Actor inflictor)
	{
		int pn = mo.PlayerNumber();
		if (inflictor && inflictor != mo)
		{
			let t = TagOf(inflictor);
			if (t) return t;
			// a strike or missile that hit at its spawn (P_CheckMissileSpawn: a punch thrown into an enemy's face, a
			// rocket fired into a wall) damages before its WorldThingSpawned: its pull starts here
			if (inflictor.bMISSILE && inflictor.target == mo)
			{
				string icn = inflictor.GetClassName();
				bool strike = IsStrike(inflictor);
				int hand = strike ? StrikeHand(mo, inflictor) : HandOf(mo, inflictor);
				let w = HandWeapon(mo, hand, strike);
				int sl = SlotOf(w);
				if ((strike && (sl == 0 || sl == 1)) || (!strike && !Helper(inflictor)))
				{
					let s = PullOf(mo, hand, w, strike);
					if (s)
					{
						Tag(inflictor, s);
						if (strike) s.fx.OnMelee(s, inflictor); else { s.missiles++; s.fx.OnMissile(s, inflictor); }
						return s;
					}
				}
				if (strike || !Helper(inflictor)) return null;	// 2.0.5n: its own gun (or the kick) has no legendary
			}
			if (IsNoFx(inflictor)) return null;	// 2.0.5n: marked at its spawn: not a legendary gun's
			string bcn = inflictor.GetClassName();
			bcn = bcn.MakeLower();
			if (bcn.IndexOf("barrel") >= 0) return null;	// 2.0.5n: a barrel the player set off
		}
		if (deliv && delivTic == level.maptime) return deliv;
		int k = pn * 2;
		if (cur[k] && lastPullTic[k] == level.maptime) return cur[k];
		if (cur[k + 1] && lastPullTic[k + 1] == level.maptime) return cur[k + 1];
		// 2.0.5n: the off hand fired this tic with no legendary and the main hand did not fire: that damage is the off gun's
		if (lastPullTic[k + 1] == level.maptime && lastPullTic[k] != level.maptime) return null;
		if (delivNoneTic == level.maptime) return null;	// 2.0.5n: a round with no legendary is landing this tic
		let w = mo.player.ReadyWeapon;
		int slot;
		let e = FxFor(pn, RSLD.MAIN, w, slot);
		if (!e) return null;
		let s = none[pn];
		if (!s) { s = new("RSLD_Shot"); none[pn] = s; }
		s.mo = mo; s.pn = pn; s.hand = RSLD.MAIN; s.weapon = w; s.slot = slot; s.rarity = RarFor(w);
		s.fx = e; s.effName = e.name; s.pull = 0; s.tic = level.maptime; s.b1 = false; s.b2 = false; s.d1 = 0; s.i1 = 0;
		return s;
	}

	// outgoing damage (RSLD_Amp.ModifyDamage)
	int Outgoing(PlayerPawn mo, int damage, Name type, Actor inflictor, Actor victim, int flags)
	{
		if (!ldOn || inDamage) return damage;
		if (inflictor) { string ic = inflictor.GetClassName(); if (ic.Left(2) == "LD" && !TagOf(inflictor)) return damage; }	// LegenDoom's own effect damage (not a projectile a pull fired: s.TagMissile)
		if (inflictor && inflictor.bMISSILE && inflictor.target == mo && !IsStrike(inflictor) && Helper(inflictor) && !TagOf(inflictor)) return damage;	// RocketGlassBreaker's 1 (round 3: a blast a rider claimed is tagged: it counts)
		let s = FindShot(mo, inflictor);
		if (!s || !s.fx) return damage;
		hit.target = victim; hit.inflictor = inflictor; hit.damage = damage; hit.setDamage = -1; hit.flags = flags;
		hit.damageType = type; hit.mult = 1.0; hit.killed = false;
		s.fx.ModifyDamage(s, hit);
		if (s.melee && s.slot == 0) RSLD_G7.Swing(s, hit);	// round 4: a fist legendary's punch x its swing speed (ld_g7_fx.zs)
		int nd = hit.setDamage >= 0 ? hit.setDamage : int(damage * hit.mult);
		if (nd != damage && RSLD.Debug())
			s.Log(String.Format("damage %d -> %d (x%.2f) on %s", damage, nd, hit.mult, victim ? victim.GetClassName() : 'none'));
		return ScaleHit(s, nd, victim);
	}

	// 3.0.5.1 LEGENDARIES SCALE WITH THE COLOUR (ld_scale.zs): the firing gun's legendary x the World Tier, one bonus on the
	// hit's final damage; the int's leftover fraction carried to the player's next hit (deterministic)
	int ScaleHit(RSLD_Shot s, int nd, Actor victim)
	{
		if (nd <= 1) return nd;	// Annoying's 1, a zeroed hit: left as the effect made it
		double b = RSLD_Scale.OfShot(s);
		if (b <= 0) return nd;
		int pn = clamp(s.pn, 0, MAXPLAYERS - 1);
		double x = nd * b + scaleCarry[pn];
		int add = int(x);
		scaleCarry[pn] = x - add;
		if (RSLD.Debug())
			s.Log(String.Format("colour bonus +%.0f%% (tier %d, %s): %d -> %d on %s", b * 100, RSLD_Scale.Tier(),
				RSLD_Data.Rarities[clamp(s.rarity, 0, 3)], nd, nd + add, victim ? victim.GetClassName() : 'none'));
		return nd + add;
	}

	bool Pickup(PlayerPawn mo, Inventory item)
	{
		if (!ldOn || !item) return false;
		int pn = mo.PlayerNumber();
		bool block = false;
		for (int s = 0; s < 9; s++)
		{
			let e = slotFx[pn * 9 + s];
			if (!e || FirstSlotOf(pn, e) != s) continue;
			if (e.OnPickup(mo, item, CopiesOf(pn, e))) block = true;
		}
		for (int i = 0; i < fx.Size(); i++)	// NEEDS_B 4a: shared effects also for a picker who owns none
			if (fx[i].anyPickup && FirstSlotOf(pn, fx[i]) < 0 && fx[i].OnPickup(mo, item, 0)) block = true;
		string icn = item.GetClassName();
		if (icn.Left(2) == "LD") slotCacheTic[pn] = -1000;	// a legendary token: refresh next tic
		return block;
	}

	int CopiesOf(int pn, RSLD_Effect e)
	{
		int n = 0;
		for (int s = 0; s < 9; s++) if (slotFx[pn * 9 + s] == e) n++;
		return n;
	}

	int FirstSlotOf(int pn, RSLD_Effect e)
	{
		for (int s = 0; s < 9; s++) if (slotFx[pn * 9 + s] == e) return s;
		return -1;
	}

	// ================================================================ hits and kills
	override void WorldThingDamaged(WorldEvent e)
	{
		if (!ldOn || inDamage) return;
		let mo = PlayerPawn(e.DamageSource);
		let t = e.Thing;
		if (mo && mo.player && t && t != mo)
		{	// the pellet whose trace is running gets what it damaged (its OnPelletEnd)
			RSLD_PelletRec r = (delivRec && delivTic == level.maptime) ? delivRec : pendRec[mo.PlayerNumber()];
			if (r && !r.ended && !r.thing) { r.thing = t; r.monster = t.bIsMonster; }
		}
		if (!mo || !mo.player || !t || t == mo || !t.bIsMonster) return;
		if (e.Inflictor) { string ic = e.Inflictor.GetClassName(); if (ic.Left(2) == "LD" && !TagOf(e.Inflictor)) return; }
		if (e.Inflictor && e.Inflictor.bMISSILE && e.Inflictor.target == mo && !IsStrike(e.Inflictor) && Helper(e.Inflictor) && !TagOf(e.Inflictor)) return;
		let s = FindShot(mo, e.Inflictor);
		if (!s || !s.fx) return;
		hit.target = t; hit.inflictor = e.Inflictor; hit.damage = e.Damage; hit.setDamage = -1; hit.flags = e.DamageFlags;
		hit.damageType = e.DamageType; hit.mult = 1.0; hit.killed = t.health <= 0;
		s.hits++;
		if (hit.killed) s.kills++;
		if (RSLD.DebugLevel() > 1) s.Log(String.Format("hit %s dmg %d hp %d%s", t.GetClassName(), e.Damage, t.health, hit.killed ? " killed" : ""));
		inDamage = true;
		s.fx.OnHit(s, hit);
		// a kill is an enemy's death: BD22's dying-body actors (DyingBaron1 ...: +ISMONSTER, +SHOOTABLE, no COUNTKILL) that
		// take the rest of a blast are not a second kill (rig 11-06: WarmUp counted 2 kills for one Baron)
		if (hit.killed && (t.bCOUNTKILL || RSLD.Has(t, "LDLegendaryMonsterToken") > 0)) s.fx.OnKill(s, hit);
		inDamage = false;
	}

	// LegenDoom's TossItem drops at the dying monster's position, read after BD22/XMVE deaths may have removed it
	override void WorldThingDied(WorldEvent e)
	{
		if (!ldOn) return;
		let t = e.Thing;
		if (!t || !t.bIsMonster) return;
		if (g3reg && g3reg.marked.Size()) g3reg.Died(t);	// round 3: TORGUE's marked enemies explode when they die (g3_core.zs)
		class<Inventory> tok = RSLD.IC("LDLegendaryMonsterToken");
		if (!tok || t.CountInv(tok) == 0) return;
		let mb = RSVR_Lookup.Find("RSQMB_Service").Next();	// the cached lookup (rsvr_lookup.zs; performance, 2026-11-27)
		int bf = (mb && mb.GetInt("bossfight", "", 0, 0, t) == 1) ? 1 : 0;
		int tr = mb ? mb.GetInt("tier", "", 0, 0, t) : -1;
		// RSQ Miniboss counts its tiers from 0 (rig 11-12: "ARRIVING: tier 0"); here 1 is the first. A thrall has no tier of
		// its own (-1): the fight's last known one.
		if (tr < 0) tr = max(1, bfTier);
		else { tr += 1; bfTier = tr; }
		deathX.Push(t.pos.x); deathY.Push(t.pos.y); deathZ.Push(t.pos.z); deathT.Push(level.maptime); deathBF.Push(bf); deathTier.Push(tr); deathBoss.Push((mb && mb.GetInt("wasboss", "", 0, 0, t) == 1) ? 1 : 0);
		// 2.0.4m: RSQ SlowMo's DOWN target (its boosted legendary champion), and the step of the bar it died in (1-3)
		let smi = RSVR_Lookup.Find("RSQSM_Service"); let sms = smi.Next();
		// A BOOSTED LEGENDARY DORMANT CHAMPION (owner 11-12 14:15: "I mean boosted legendary dormant champions. Not down revenge
		// targets unless they are boosted dormant legendary champions. Not thralls."): what the monster IS, not who made it --
		// a LegenDoom legendary (boosted by LegenDoom, and here it has just died as one) that is also a Champion (Champions'
		// champion_PersistentInfo; its powers dormant until the legendary transformed), and not part of a Bossfight. The
		// value is its drop row: the DOWN bar's step when it is also RSQ SlowMo's DOWN target, else the first.
		class<Inventory> chc = RSLD.IC("champion_PersistentInfo");
		bool champ = chc && t.FindInventory(chc);
		// (or a Champion by a colour token given by name, as RSQ SlowMo's DOWN and RSQ Miniboss make them)
		for (let ci = t.Inv; ci && !champ; ci = ci.Inv) { string cn = ci.GetClassName(); if (cn.Left(9) ~== "champion_" && cn.IndexOf("Token") >= 0) champ = true; }
		int dstep = sms ? sms.GetInt("down.target", "", 0, 0, t) : 0;
		deathDown.Push((champ && bf == 0) ? max(1, dstep) : 0);
		if (deathT.Size() > 16) { deathX.Delete(0); deathY.Delete(0); deathZ.Delete(0); deathT.Delete(0); deathBF.Delete(0); deathTier.Delete(0); deathBoss.Delete(0); deathDown.Delete(0); }
		if (RSLD.Debug() && bf) Console.Printf("RSLD legendary died: %s came with a miniboss fight", t.GetClassName());
	}

	bool DeathSpot()
	{
		for (int i = deathT.Size() - 1; i >= 0; i--)
		{
			if (level.maptime - deathT[i] > 105) break;
			spot = (deathX[i], deathY[i], deathZ[i] + 24);
			return true;
		}
		return false;
	}

	static bool BossfightOnly()
	{
		cvar c = cvar.FindCvar("rsld_bossfight_only");
		if (c && !c.GetBool()) return false;
		if (!RSLD_KioskService.Economy()) return false;	// 2.0.5w Legendary Economy off: LegenDoom's own drops
		if (!RSLD.AC("champion_Token")) return false;
		let mb = RSVR_Lookup.Find("RSQMB_Service").Next();	// the cached lookup (rsvr_lookup.zs; performance, 2026-11-27)
		return mb && mb.GetInt("bossfights", "", 0, 0, null) == 1;
	}

	int DropFromBossfight(vector3 at)
	{
		bool origin = abs(at.x) < 64 && abs(at.y) < 64;
		int best = -1; double bd = 1e12;
		for (int i = deathT.Size() - 1; i >= 0; i--)
		{
			if (level.maptime - deathT[i] > 105) break;
			if (origin) { dropX = deathX[i]; dropY = deathY[i]; dropTier = i < deathTier.Size() ? deathTier[i] : 1; dropBoss = i < deathBoss.Size() ? deathBoss[i] : 0; dropDown = i < deathDown.Size() ? deathDown[i] : 0; return i < deathBF.Size() ? deathBF[i] : -1; }
			double dx = deathX[i] - at.x, dy = deathY[i] - at.y, d = dx * dx + dy * dy;
			if (d < bd) { bd = d; best = i; }
		}
		if (best < 0 || bd > 256.0 * 256.0 || best >= deathBF.Size()) return -1;
		dropX = deathX[best]; dropY = deathY[best];
		dropTier = best < deathTier.Size() ? deathTier[best] : 1;
		dropBoss = best < deathBoss.Size() ? deathBoss[best] : 0;
		dropDown = best < deathDown.Size() ? deathDown[best] : 0;
		return deathBF[best];
	}

	// ================================================================ per tic
	override void WorldTick()
	{
		if (!ldOn) return;
		for (int sp = 0; sp < MAXPLAYERS; sp++)	// 2.0.5q: each gun its own legendary, the one in hand in LegenDoom's place
			if (playeringame[sp] && players[sp].mo && players[sp].mo.health > 0) SyncLegends(sp, players[sp].mo);
		// the pulls of the last tic: ammo taken is known now
		for (int i = 0; i < pend.Size(); i++)
		{
			let s = pend[i];
			if (!s.mo || s.afterDone) continue;
			s.afterDone = true;
			int k = s.pn * 2 + s.hand;
			if (snapW[k] == s.weapon || s.weapon)
			{
				s.magTaken = max(0, s.preMag - MagOf(s.weapon));
				s.resTaken = max(0, s.preRes - ResOf(s.weapon));
				s.ammoTaken = s.magTaken + s.resTaken;
			}
			if (RSLD.DebugLevel() > 1) s.Log(String.Format("after pull: pellets %d missiles %d hits %d kills %d ammo taken %d (mag %d) [mag %d -> %d, res %d -> %d]", s.pellets, s.missiles, s.hits, s.kills, s.ammoTaken, s.magTaken, s.preMag, MagOf(s.weapon), s.preRes, ResOf(s.weapon)));
			s.fx.AfterPull(s);
		}
		pend.Clear();
		deliv = null; delivRec = null;
		for (int i = roundQ.Size() - 1; i >= 0; i--)	// a pellet that never got its round (a handler took it)
			if (level.maptime - roundQ[i].s.lastTic > 2) { let r = roundQ[i]; roundQ.Delete(i); r.carried = false; EndRec(r, RSLD.RES_NONE, (0, 0, 0)); }
		for (int i = open.Size() - 1; i >= 0; i--)
		{
			let s = open[i];
			if (!s.mo) { open.Delete(i); continue; }
			if (s.lastTic >= level.maptime - 1) continue;	// a pump volley may still continue
			bool timeout = level.maptime - s.tic > 128;
			if (s.recsOpen > 0 && !timeout) continue;
			if (timeout)
				for (int k = tagR.Size() - 1; k >= 0; k--) if (tagR[k] && tagR[k].s == s && !tagR[k].ended) EndRec(tagR[k], RSLD.RES_NONE, (0, 0, 0));
			let pr = pendRec[s.pn];
			if (pr && pr.s == s && !pr.ended) EndRec(pr, RSLD.RES_NONE, (0, 0, 0));
			s.endDone = true;
			open.Delete(i);
			if (RSLD.DebugLevel() > 1) s.Log(String.Format("pull end: %d pellets, %d recs", s.pellets, s.recsTotal));
			if (s.fx) s.fx.OnPullEnd(s);
		}
		if (level.maptime % 35 == 0)
			for (int i = tagA.Size() - 1; i >= 0; i--) if (!tagA[i]) { tagA.Delete(i); tagS.Delete(i); tagR.Delete(i); }
		for (int pn = 0; pn < MAXPLAYERS; pn++)
		{
			if (!playeringame[pn] || !players[pn].mo) continue;
			TickPlayer(pn, players[pn].mo);
		}
	}

	void TickPlayer(int pn, PlayerPawn p)
	{
		let amp = p.FindInventory("RSLD_Amp");
		if (!amp) { p.GiveInventory("RSLD_Amp", 1); amp = p.FindInventory("RSLD_Amp"); }
		// NEEDS_B 3a: first in the inventory chain, or an owned ammo's HandlePickup (true for its own class) ends
		// the chain before RSLD_Amp sees the pickup (inventory.zs TryPickup; AddInventory puts new items first)
		if (amp && p.Inv != amp) { p.RemoveInventory(amp); p.AddInventory(amp); }
		let pl = p.player;
		// LegenDoom's own weapons leave; their tokens stay
		for (int s = 0; s < 9; s++)
		{
			class<Inventory> lc = RSLD_Data.LDWeapons[s];
			if (!lc) continue;
			let w = p.FindInventory(lc);
			if (!w) continue;
			bool hw = (pl.ReadyWeapon == w || pl.PendingWeapon == w);
			class<Inventory> act = "LD" .. RSLD_Data.Slots[s] .. "EffectActive";
			if (act && p.CountInv(act) > 0)
			{
				class<Weapon> g = GiveClassFor(s, p);
				if (g && !OwnsGun(p, s, g)) p.GiveInventory(g, 1);
			}
			if (RSLD.Debug()) Console.Printf("RSLD: took LegenDoom's %s from player %d", w.GetClassName(), pn);
			p.RemoveInventory(w);
			w.Destroy();
			if (hw) { pl.PendingWeapon = WP_NOCHANGE; p.PickNewWeapon(null); }
			slotCacheTic[pn] = -1000;
		}
		if (level.maptime % 35 == pn)
		{
			for (int s = 0; s < 9; s++)
			{
				class<Inventory> u = "LD" .. RSLD_Data.Slots[s] .. "_Unlock";
				if (u && p.CountInv(u) == 0 && OwnsFamily(p, s)) p.GiveInventory(u, 1);
			}
		}
		if (level.maptime - slotCacheTic[pn] >= 17) { slotCacheTic[pn] = level.maptime; Migrate(p); SyncLegends(pn, p); }
		RefreshSlots(pn, p);
		if (level.maptime == 6) MapStart(pn, p);
		Battlerage(p);

		// passives
		for (int s = 0; s < 9; s++)
		{
			let e = slotFx[pn * 9 + s];
			if (e && e.passive && FirstSlotOf(pn, e) == s) e.Owned(p, CopiesOf(pn, e));
		}
		for (int i = 0; i < fx.Size(); i++)
			if (fx[i].anyPickup && fx[i].passive && FirstSlotOf(pn, fx[i]) < 0) fx[i].Owned(p, 0);
		// Perfect's jam (round 2, item 7): LegenDoom's LDPerfectJammed is per player (owner: a miss jams both hands); the
		// gun in a hand is blocked while it carries Perfect. BD22 VR's fire states read these two tokens (their first
		// line: A_JumpIf(... CountInv("RSLD_JamMain" / "RSLD_JamOff") ..., "RSLD_Jammed")).
		for (int hand = 0; hand < 2; hand++)
		{
			bool jam = RSLD_G2.Jammed(p, hand);
			class<Inventory> tok = "RSLD_JamMain";
			if (hand == RSLD.OFF) tok = "RSLD_JamOff";
			bool had = p.CountInv(tok) > 0;
			if (jam && !had) { p.GiveInventory(tok, 1); if (RSLD.Debug()) Console.Printf("RSLD %d Perfect: %s hand JAMMED (trigger blocked)", level.maptime, RSLD.HandName(hand)); }
			else if (!jam && had) { p.TakeInventory(tok, 1); if (RSLD.Debug()) Console.Printf("RSLD %d Perfect: %s hand jam cleared", level.maptime, RSLD.HandName(hand)); }
		}
		infoWas = RSLD_LDSounds.InfoTick(p, infoWas);	// round 4: LegenDoom's info screen sounds under the mute option
		if (level.maptime % 5 == pn % 5) DualWieldGate(pn, p);	// round 4 (owner): BD22's Dual Pistols only from DualWield
		RSLD_G6.StandDown(self, p);	// round 3 (owner Q12): BD22 VR's secondaries stand down for a legendary power (g6_ammo.zs)
		// the guns in the hands
		for (int hand = 0; hand < 2; hand++)
		{
			int k = pn * 2 + hand;
			let w = HandWeapon(p, hand);	// round 4: the off hand's free fist carries the Fists slot's legendary
			if (w != heldW[k])
			{
				heldW[k] = w; heldSince[k] = level.maptime;
				class<Inventory> pc = RSLD.IC("LDPatientCounter");	// LegenDoom empties it on select and deselect
				if (pc && hand == RSLD.MAIN) p.TakeInventory(pc, 999);
			}
			prevW[k] = snapW[k]; prevMag[k] = snapMag[k]; prevRes[k] = snapRes[k];
			snapW[k] = w; snapMag[k] = MagOf(w); snapRes[k] = ResOf(w);
			if (!w) continue;
			int slot;
			let e = FxFor(pn, hand, w, slot);
			if (!e) continue;
			held.mo = p; held.pn = pn; held.hand = hand; held.slot = slot; held.rarity = RarFor(w);
			held.weapon = w; held.fx = e;
			held.attacking = (pl.cmd.buttons & (hand == RSLD.OFF ? BT_OFFHANDATTACK : (BT_ATTACK | BT_ALTATTACK))) != 0;
			held.idle = level.maptime - max(lastPullTic[k], heldSince[k]);
			e.WhileHeld(held);
		}
	}

	int LastPull(int pn, int hand) { return lastPullTic[pn * 2 + hand]; }

	// owner, round 4: "DualWield: with LegenDoom loaded, BD22's own Dual Pistols weapon unlocks only from the DualWield
	// legendary (our VR pistol-in-each-hand is unaffected)". The pistol slot's legendary is DualWield: BD22's DualPistols
	// is given (once; it stays while the legendary does). Anything else: DualPistols is taken (a cheat's give all, BD22's
	// own twin-pistol path); a rig-probe-forced effect on the slot leaves it be (rig only).
	bool infoWas;	// LegenDoom's info screen was open (consoleplayer: ldsounds.zs InfoTick)
	bool keepDual;	// rig probe only (netevent rsld_keepdual 1): the gate leaves a given DualPistols be (Perfect's proof on it)
	static bool OwnsFamilyBut(Actor a, int s, class<Inventory> but)
	{
		for (int i = 0; i < RSLD_Data.Family.Size(); i++)
		{
			Array<string> f; RSLD_Data.Family[i].Split(f, "|");
			if (f[0].ToInt() != s) continue;
			class<Inventory> c = f[1];
			if (c && c != but && a.CountInv(c) > 0) return true;
		}
		return false;
	}

	void DualWieldGate(int pn, PlayerPawn p)
	{
		class<Inventory> dc = RSLD.IC("DualPistols");
		if (!dc) return;
		int dr, dl;
		let dw = Weapon(p.FindInventory(dc));
		let bp0 = Weapon(p.FindInventory("BrutalPistol"));
		bool on = (bp0 && RSLD_GunBind.EffOf(bp0, dr, dl) ~== "DualWield") || (dw && RSLD_GunBind.EffOf(dw, dr, dl) ~== "DualWield");
		let have = Weapon(p.FindInventory(dc));
		if (on && !have)
		{
			p.GiveInventory(dc, 1);
			if (RSLD.Debug()) Console.Printf("RSLD %d DualWield: BD22's Dual Pistols unlocked by the pistol's DualWield legendary", level.maptime);
		}
		else if (!on && have && !probeOn[pn * 9 + 2] && !keepDual)
		{
			let pl = p.player;
			bool held = pl.ReadyWeapon == have || pl.PendingWeapon == have;
			p.RemoveInventory(have);
			have.Destroy();
			// BD22's DualPistols took the single pistol when it was selected (DualPistol.dec Select): it comes back
			class<Inventory> bc = RSLD.IC("BrutalPistol");
			if (bc && !OwnsFamilyBut(p, 2, dc)) p.GiveInventory(bc, 1);
			if (held)
			{
				let bp = bc ? Weapon(p.FindInventory(bc)) : null;
				pl.PendingWeapon = bp ? bp : WP_NOCHANGE;
				if (!bp) p.PickNewWeapon(null);
			}
			if (RSLD.Debug()) Console.Printf("RSLD %d DualWield: BD22's Dual Pistols taken (the pistol carries no DualWield legendary)", level.maptime);
		}
	}

	// LegenDoom's start buffs run from its own ENTER/RESPAWN script (LD_ApplyStartBuffs); OnMapStart is ours
	void MapStart(int pn, PlayerPawn p)
	{
		RefreshSlots(pn, p);
		for (int s = 0; s < 9; s++)
		{
			let e = slotFx[pn * 9 + s];
			if (e && FirstSlotOf(pn, e) == s) e.OnMapStart(p, CopiesOf(pn, e));
		}
	}

	override void PlayerRespawned(PlayerEvent e)
	{
		if (!ldOn) return;
		let p = players[e.PlayerNumber].mo;
		if (p) MapStart(e.PlayerNumber, p);
	}

	// Battlerage: LegenDoom's LDBattlerageSpeedBoost timer -> the engine's double firing speed for as long
	static void Battlerage(PlayerPawn p)
	{
		class<Inventory> bc = RSLD.IC("LDBattlerageSpeedBoost");
		let ld = bc ? Powerup(p.FindInventory(bc)) : null;
		let mine = Powerup(p.FindInventory("RSLD_Haste"));
		if (ld && ld.EffectTics > 0)
		{
			if (!mine) { p.GiveInventory("RSLD_Haste", 1); mine = Powerup(p.FindInventory("RSLD_Haste")); }
			if (mine) mine.EffectTics = ld.EffectTics;
		}
		else if (mine) mine.Destroy();
	}

	// ================================================================ monster groups
	bool InGroup(Actor t, string e)
	{
		int bit = -1;
		for (int i = 0; i < GroupNames.Size(); i++) if (GroupNames[i] ~== e) bit = i;
		if (bit < 0) return false;
		if (bit == 7) { class<Inventory> tok = RSLD.IC("LDLegendaryMonsterToken"); return tok && t.CountInv(tok) > 0; }
		if (bit == 6 && t.bBOSS) return true;
		class<Actor> c = t.GetClass();
		int m = -1;
		for (int i = 0; i < grpCls.Size(); i++) if (grpCls[i] == c) { m = grpMask[i]; break; }
		if (m < 0)
		{
			m = 0;
			string n = t.GetClassName();
			class<Actor> root = Actor.GetReplacee(c);
			if (IsAny(t, root, "Zombieman|ShotgunGuy|ChaingunGuy|WolfensteinSS") || Has(n, "Zombie|Sergeant|Commando|Former|Trooper")) m |= 1;
			if (IsAny(t, root, "DoomImp|Archvile") || Has(n, "Imp|Vile")) m |= 2;
			if (IsAny(t, root, "Demon|Spectre") || (Has(n, "Demon|Spectre|Spectro|Pinky") && !Has(n, "Cyber|Caco"))) m |= 4;
			if (IsAny(t, root, "LostSoul|Cacodemon|PainElemental") || Has(n, "Caco|LostSoul|PainElemental")) m |= 8;
			if (IsAny(t, root, "Arachnotron|Revenant|Fatso") || Has(n, "Arachno|Revenant|Mancub|Fatso")) m |= 16;
			if (IsAny(t, root, "HellKnight|BaronOfHell") || Has(n, "Knight|Baron")) m |= 32;
			if (IsAny(t, root, "Cyberdemon|SpiderMastermind") || Has(n, "Cyberdemon|Mastermind")) m |= 64;
			grpCls.Push(c); grpMask.Push(m);
		}
		return (m & (1 << bit)) != 0;
	}

	static bool IsAny(Actor t, class<Actor> root, string list)
	{
		Array<string> l; list.Split(l, "|");
		for (int i = 0; i < l.Size(); i++)
		{
			class<Actor> c = l[i];
			if (c && (t is c || root == c)) return true;
		}
		return false;
	}

	static bool Has(string n, string list)
	{
		Array<string> l; list.Split(l, "|");
		n = n.MakeLower();
		for (int i = 0; i < l.Size(); i++) if (n.IndexOf(l[i].MakeLower()) >= 0) return true;
		return false;
	}

	// ================================================================ menu actions and the rig probe
	// a slot's LegenDoom tokens taken off (its legendary out of LegenDoom's place; the gun keeps it in RSLD_GunBind)
	void ClearSlotTokens(PlayerPawn p, int s)
	{
		if (!p) return;
		string sn = RSLD_Data.Slots[s];
		string pa = "LD" .. sn .. "EffectActive", pl = "LD" .. sn .. "Legendary", pe = "LD" .. sn .. "Effect_";
		string ul = "LD" .. sn .. "UpgradeLevel", um = "LD" .. sn .. "UpgradeMeter";
		for (let i = p.Inv; i; )
		{
			let nx = i.Inv;
			string cn = i.GetClassName();
			if (cn ~== pa || cn.Left(pl.Length()) ~== pl || cn.Left(pe.Length()) ~== pe || cn ~== ul || cn ~== um) { p.RemoveInventory(i); i.Destroy(); }
			i = nx;
		}
	}

	// the state LegenDoom keeps in slot s for the gun mirrored there (Upgrading's level and meter: ld_g8_rules.zs raises
	// them in the slot's tokens) back into that gun's record
	void Capture(PlayerPawn p, int s)
	{
		let b = RSLD_GunBind.Get(p);
		if (!b || b.gun[s] == 'None') return;
		int i = b.Find(b.gun[s]);
		if (i < 0) return;
		string sn = RSLD_Data.Slots[s];
		b.lgLvl[i] = RSLD.Has(p, "LD" .. sn .. "UpgradeLevel");
		b.lgMtr[i] = RSLD.Has(p, "LD" .. sn .. "UpgradeMeter");
	}

	// record i into LegenDoom's slot place (its tokens, as LegenDoom's own pickup gives them, and its Upgrading state)
	void Project(PlayerPawn p, int s, int i, bool capture = true)
	{
		let b = RSLD_GunBind.Get(p, true);
		if (!b || i < 0 || i >= b.lgGun.Size()) return;
		if (capture) Capture(p, s);
		ClearSlotTokens(p, s);
		b.gun[s] = b.lgGun[i];
		string sn = RSLD_Data.Slots[s], eff = b.lgEff[i];
		RSLD.Give(p, "LD" .. sn .. "EffectActive");
		if (b.lgRar[i] >= 0) RSLD.Give(p, "LD" .. sn .. "Legendary" .. RSLD_Data.Rarities[clamp(b.lgRar[i], 0, 3)]);
		class<Inventory> tok = "LD" .. sn .. "Effect_" .. eff;
		if (tok) p.GiveInventory(tok, 1);
		else if (eff != "" && RSLD.Debug()) Console.Printf("RSLD: LegenDoom has no LD%sEffect_%s token: %s's %s is ours alone", sn, eff, b.lgGun[i], eff);
		if (b.lgLvl[i] > 0) RSLD.Give(p, "LD" .. sn .. "UpgradeLevel", b.lgLvl[i]);
		if (b.lgMtr[i] > 0) RSLD.Give(p, "LD" .. sn .. "UpgradeMeter", b.lgMtr[i]);
		RefreshSlots(p.PlayerNumber(), p);
	}

	// LegenDoom's slot place emptied (its gun keeps its record)
	void Unproject(PlayerPawn p, int s)
	{
		let b = RSLD_GunBind.Get(p);
		Capture(p, s);
		ClearSlotTokens(p, s);
		if (b) b.gun[s] = 'None';
		RefreshSlots(p.PlayerNumber(), p);
	}

	// the guns in hand mirrored into LegenDoom's places (main hand first, then the off hand if it may carry one; a slot both
	// hands' guns belong to mirrors the main hand's). Each hand's own effect never depends on this (FxFor).
	void SyncLegends(int pn, PlayerPawn p)
	{
		let b = RSLD_GunBind.Get(p);
		if (!b || b.lgGun.Size() == 0) return;
		int done = -1;
		for (int h = 0; h < 2; h++)
		{
			Weapon w = h == 0 ? p.player.ReadyWeapon : HandWeapon(p, RSLD.OFF);
			if (!w || (h == 1 && !OffOn())) continue;
			int s = GroupSlot(w);
			if (s < 0 || s == done) continue;
			int i = b.Find(w.GetClassName());
			if (i < 0) continue;
			done = s;
			if (b.gun[s] == b.lgGun[i] || holdSlot[pn * 9 + s] > level.maptime) continue;
			Project(p, s, i);
			if (RSLD.Debug()) Console.Printf("RSLD swap: slot %s now mirrors %s's legendary %s", RSLD_Data.Slots[s], b.lgGun[i], b.lgEff[i]);
		}
	}

	// LEGENDOOM'S OWN TOKENS ON NO GUN (its Start Options, a save from before per-gun legendaries, anything LegenDoom gives
	// itself): given to a gun of that slot -- the one in hand, else the group's own gun the player carries, else any gun of
	// the group he carries, else the group's own gun -- so no legendary is ever shared by a whole group again
	void Migrate(PlayerPawn p)
	{
		if (!p || !p.player) return;
		for (int s = 0; s < 9; s++)
		{
			let b = RSLD_GunBind.Get(p);
			if (b && b.gun[s] != 'None' && b.Find(b.gun[s]) >= 0) continue;
			string eff = RSLD_Reroll.EffectOf(p, s);
			string sn = RSLD_Data.Slots[s];
			if (eff == "" && RSLD.Has(p, "LD" .. sn .. "EffectActive") == 0) continue;
			int rar = -1;
			for (int k = 0; k < 4; k++) if (RSLD.Has(p, "LD" .. sn .. "Legendary" .. RSLD_Data.Rarities[k]) > 0) rar = k;
			// 3.0.5.2: only a gun the effect may go on (the roll rule's gun part, RSLD_Reroll.Fits: Energetic on the BFG 9000
			// only, no projectile effect on the RailGun); the slot's own gun (RSLD_Data.Give) always fits
			Name g = 'None';
			for (int h = 0; h < 2 && g == 'None'; h++)
			{
				let w = HandWeapon(p, h);
				if (GroupSlot(w) == s && !RSLD_GunBind.Carries(w, s) && RSLD_Reroll.Fits(eff, w.GetClassName())) g = RSLD_Data.BaseGun(w.GetClassName());
			}
			class<Weapon> give = GiveClassFor(s, p);
			if (give && !RSLD_Reroll.Fits(eff, give.GetClassName())) give = null;
			if (g == 'None' && give && RSLD_GunBind.OwnsGun(p, give.GetClassName()) && !(b && b.Find(give.GetClassName()) >= 0)) g = give.GetClassName();
			for (int i = 0; i < famCls.Size() && g == 'None'; i++)
				if (famSlot[i] == s && p.CountInv(famCls[i]) > 0 && !(b && b.Find(famCls[i].GetClassName()) >= 0) && RSLD_Reroll.Fits(eff, famCls[i].GetClassName())) g = RSLD_Data.BaseGun(famCls[i].GetClassName());
			if (g == 'None') g = give ? Name(give.GetClassName()) : Name(RSLD_Data.Give[s]);
			b = RSLD_GunBind.Get(p, true);
			int i = b.Add(g, s, rar, eff, RSLD.Has(p, "LD" .. sn .. "UpgradeLevel"), RSLD.Has(p, "LD" .. sn .. "UpgradeMeter"));
			b.gun[s] = b.lgGun[i];
			if (RSLD.Debug()) Console.Printf("RSLD: LegenDoom's %s legendary %s (no gun of ours) is now %s's own", sn, eff, b.lgGun[i]);
		}
	}

	// a legendary given to a gun (a pickup, the rig probe, other files through RSLD_Legend.Set): its record, and LegenDoom's
	// place for it now (hold > 0: kept there that many tics, so LegenDoom's pickup screen shows it). eff "": the gun's
	// legendary removed.
	void SetGunLegendary(PlayerPawn p, Name gun, int s, string eff, int rar, int hold = 0, int lvl = 0, int mtr = 0)
	{
		if (!p || s < 0 || s > 8) return;
		Name base = RSLD_Data.BaseGun(gun);
		let b = RSLD_GunBind.Get(p, eff != "");
		if (eff == "")
		{
			if (!b) return;
			if (b.gun[s] == base) Unproject(p, s);
			b.Remove(base);
			RefreshSlots(p.PlayerNumber(), p);
			return;
		}
		Capture(p, s);	// the gun mirrored there now keeps its Upgrading state (before this gun's record is written)
		int i = b.Add(base, s, rar, eff, lvl, mtr);
		Project(p, s, i, false);
		holdSlot[p.PlayerNumber() * 9 + s] = level.maptime + hold;
	}

	static int RarityFromRolls(int s, string eff)
	{
		for (int i = 0; i < RSLD_Tables.Rolls.Size(); i++)
		{
			Array<string> f; RSLD_Tables.Rolls[i].Split(f, "|");
			if (f.Size() == 3 && f[0] ~== RSLD_Data.Slots[s] && f[2] ~== eff)
				for (int r = 0; r < 4; r++) if (f[1] ~== RSLD_Data.Rarities[r]) return r;
		}
		return -1;
	}

	override void NetworkProcess(ConsoleEvent e)
	{
		if (!ldOn) return;
		int pn = e.Player;
		if (pn < 0 || pn >= MAXPLAYERS || !playeringame[pn]) return;
		let p = players[pn].mo;
		if (!p) return;
		string n = e.Name;
		if (n == "rsld_drop" || n == "rsldp_drop") { DropHeld(pn, p); return; }
		// a rig probe (2.0.5p): a legendary of slot Args[0] handed straight to this player, as a pickup touched
		if (n == "rsld_testlegend")
		{
			int ts = clamp(e.Args[0], 0, 8);
			let tp = RSLD_LegendaryPickup(Actor.Spawn("RSLD_LegendaryPickup", p.pos));
			if (tp) { tp.Setup(ts, 0, ""); bool ok; Actor dummy; [ok, dummy] = tp.CallTryPickup(p); if (!ok && tp) tp.Destroy(); }
			return;
		}
		if (n.Left(7) == "rsld_fx")
		{
			// 2026-12-07: on the held gun only (its own record), never its whole group
			let pw = p.player.ReadyWeapon;
			int s = GroupSlot(pw);
			if (s < 0) { Console.Printf("RSLD probe: %s is not a legendary gun", pw ? pw.GetClassName() : 'nothing'); return; }
			Name pg = RSLD_Data.BaseGun(pw.GetClassName());
			if (n == "rsld_fx_clear") { SetGunLegendary(p, pg, s, "", 0); probeOn[pn * 9 + s] = false; Console.Printf("RSLD probe: cleared %s (slot %s)", pg, RSLD_Data.Slots[s]); return; }
			string eff = n.Mid(8);
			let x = FindFx(eff);
			int rr = RarityFromRolls(s, eff);
			int rar = e.Args[0] > 0 ? e.Args[0] - 1 : max(rr, 0);
			SetGunLegendary(p, pg, s, eff, rar);
			probeOn[pn * 9 + s] = true;
			Console.Printf("RSLD probe: %s on %s slot %s rarity %s%s%s", eff, p.player.ReadyWeapon.GetClassName(), RSLD_Data.Slots[s],
				RSLD_Data.Rarities[clamp(rar, 0, 3)], x ? "" : " (NO RSLD_Fx class: not carried)", rr < 0 ? " (LegenDoom never rolls it on this slot)" : "");
			if (x)
			{
				let s0 = FindShot(p, null);
				if (s0) x.OnProbe(s0);
			}
			return;
		}
		if (n.Left(11) == "rsld_target")
		{
			string cls = n.Mid(12);
			double d = e.Args[0] > 0 ? e.Args[0] : 160;
			class<Actor> c = cls;
			if (!c) { Console.Printf("RSLD probe: no class %s", cls); return; }
			// where the gun in the main hand points (VR: the controller's AttackDir), on the floor
			Vector3 at = p.Vec3Angle(d, p.angle);
			if (p.OverrideAttackPosDir)
			{
				Vector3 ad = p.AttackDir(p, p.angle, p.pitch);
				at = p.Vec3Angle(d, ad.x);
			}
			let m = Actor.Spawn(c, at, NO_REPLACE);	// the class asked for (BD22 class names: RifleZombie, Imp, BullDemon...)
			if (!m) return;
			m.angle = m.AngleTo(p);
			if (e.Args[2] == 2)	// round 4: a HOSTILE still target (seekers, sprays and autoaim take it; it never walks or attacks)
			{
				m.speed = 0; m.vel = (0, 0, 0);
				let hold = new("RSLD_ProbeHold"); hold.m = m;
			}
			else if (e.Args[2] > 0) { m.bFRIENDLY = true; m.speed = 0; m.vel = (0, 0, 0); m.bDONTTHRUST = true; }	// arg 3 > 0: a still dummy (speed 0: it does not walk; friendly: it does not fight)
			probeTargets.Push(m);
			if (e.Args[1] > 0) m.health = e.Args[1];
			Vector3 gd = p.OverrideAttackPosDir ? p.AttackDir(p, p.angle, p.pitch) : (p.angle, p.pitch, 0);
			Console.Printf("RSLD probe: target %s (%s) at %.0f (%.0f %.0f), health %d; player at (%.0f %.0f) angle %.1f pitch %.1f, gun angle %.1f pitch %.1f",
				m.GetClassName(), cls, d, m.pos.x, m.pos.y, m.health, p.pos.x, p.pos.y, p.angle, p.pitch, gd.x, gd.y);
			return;
		}
		// rig probe helpers (TEST: never in a menu): player health, inventory checks on the player / last target
		if (n == "rsld_home")	// round 4: the player back at <x> <y> (the rig's arena start), facing east, standing still
		{
			p.SetOrigin((e.Args[0], e.Args[1], p.floorz), false);
			p.vel = (0, 0, 0);
			p.angle = 0; p.pitch = 0;
			Console.Printf("RSLD probe: player at (%.0f %.0f), holding %s", p.pos.x, p.pos.y, p.player.ReadyWeapon ? p.player.ReadyWeapon.GetClassName() : 'nothing');
			return;
		}
		if (n == "rsld_keepdual") { keepDual = e.Args[0] != 0; Console.Printf("RSLD probe: the DualWield gate %s a given DualPistols", keepDual ? "keeps" : "no longer keeps"); return; }
		if (n.Left(11) == "rsld_punch:")	// round 4: a test punch from hand <0 main | 1 off> at <args 0> / 100 m/s (rsq/fists.zs's record)
		{
			RSLD_G7.TestPunch(p, n.Mid(11).ToInt() == 1 ? RSLD.OFF : RSLD.MAIN, e.Args[0] / 100.0);
			return;
		}
		if (n == "rsld_menusnd")	// round 4: what the menu delegate plays for QuestZDoom's menu sounds now (ldsounds.zs)
		{
			static const string MS[] = { "menu/activate", "menu/cursor", "menu/choose", "menu/backup", "menu/change", "menu/clear" };
			string l = "";
			for (int i = 0; i < MS.Size(); i++) l = l .. String.Format(" %s -> %s", MS[i], RSLD_MenuSounds.Map(MS[i]));
			Console.Printf("RSLD probe: menu sounds (muted %s):%s", RSLD_LDSounds.Muted() ? "yes" : "no", l);
			return;
		}
		if (n.Left(12) == "rsld_health:") { p.A_SetHealth(n.Mid(12).ToInt()); Console.Printf("RSLD probe: health %d", p.health); return; }
		if (n.Left(9) == "rsld_has:" || n.Left(10) == "rsld_thas:")
		{
			bool tg = n.Left(10) == "rsld_thas:";
			string cls = n.Mid(tg ? 10 : 9);
			Actor who = p;
			if (tg) { who = null; for (int i = probeTargets.Size() - 1; i >= 0 && !who; i--) who = probeTargets[i]; }
			if (!who) { Console.Printf("RSLD probe: no target"); return; }
			class<Inventory> c = cls;
			let it = c ? who.FindInventory(c, true) : null;
			let pw = Powerup(it);
			Console.Printf("RSLD probe: %s %s has %s x%d%s health %d speed %.1f%s", tg ? "target" : "player", who.GetClassName(), cls, it ? it.Amount : 0,
				pw ? String.Format(" (%d tics)", pw.EffectTics) : "", who.health, who.speed, who.bFRIGHTENED ? " frightened" : "");
			return;
		}
		if (n.Left(11) == "rsld_count:")	// actors whose class name starts with the prefix
		{
			string pre = n.Mid(11);
			int k = 0;
			let it = ThinkerIterator.Create("Actor");
			Actor a;
			while (a = Actor(it.Next())) { string cn = a.GetClassName(); if (cn.Left(pre.Length()) ~== pre) k++; }
			Console.Printf("RSLD probe: %d actors %s*", k, pre);
			return;
		}
		if (n == "rsld_cleartargets")	// round 4: and every other monster left in the level (BD22's headshot / dying replacements)
		{
			int k = 0;
			for (int i = 0; i < probeTargets.Size(); i++) if (probeTargets[i]) { probeTargets[i].Destroy(); k++; }
			probeTargets.Clear();
			let mi = ThinkerIterator.Create("Actor");
			Actor ma;
			while (ma = Actor(mi.Next())) if (ma.bISMONSTER && !ma.player) { ma.Destroy(); k++; }
			Console.Printf("RSLD probe: %d targets removed", k);
			return;
		}
		if (n == "rsld_legtarget")	// make the last target a LegenDoom legendary (its token, as LDMonsterInit gives)
		{
			for (int i = probeTargets.Size() - 1; i >= 0; i--) if (probeTargets[i]) { RSLD.Give(probeTargets[i], "LDLegendaryMonsterToken"); Console.Printf("RSLD probe: %s is legendary", probeTargets[i].GetClassName()); break; }
			return;
		}
		if (n.Left(9) == "rsld_amm:")	// the held gun's magazine / reserve
		{
			let w = p.player.ReadyWeapon;
			Console.Printf("RSLD probe: %s magazine %d reserve %d", w ? w.GetClassName() : 'none', MagOf(w), ResOf(w));
			return;
		}
		if (n == "rsld_mapstart")	// rig probe: what the map start / respawn does (OnMapStart of every owned effect)
		{
			MapStart(pn, p);
			return;
		}
		if (n == "rsld_owned")
		{
			RefreshSlots(pn, p);
			for (int s = 0; s < 9; s++)
			{
				string en = slotEff[pn * 9 + s];
				if (en == "") continue;
				let x = slotFx[pn * 9 + s];
				Console.Printf("RSLD owned: %s %s %s copies %d%s", RSLD_Data.Slots[s], slotRar[pn * 9 + s] >= 0 ? RSLD_Data.Rarities[slotRar[pn * 9 + s]] : "?", en,
					RSLD.Count(p, en), x ? "" : " (not carried)");
			}
			// 2026-12-07: every gun's own legendary (RSLD_GunBind), and what each hand fires with
			let gb = RSLD_GunBind.Get(p);
			for (int i = 0; gb && i < gb.lgGun.Size(); i++)
				Console.Printf("RSLD gun: %s slot %s %s %s level %d meter %d%s", gb.lgGun[i], RSLD_Data.Slots[clamp(gb.lgSlot[i], 0, 8)], gb.lgRar[i] >= 0 ? RSLD_Data.Rarities[clamp(gb.lgRar[i], 0, 3)] : "?",
					gb.lgEff[i], gb.lgLvl[i], gb.lgMtr[i], gb.gun[clamp(gb.lgSlot[i], 0, 8)] == gb.lgGun[i] ? " (in LegenDoom's place)" : "");
			for (int hand = 0; hand < 2; hand++)
			{
				let w = HandWeapon(p, hand);
				int hs;
				let x = w ? FxFor(pn, hand, w, hs) : null;
				Console.Printf("RSLD hand: %s %s -> %s (%s)", RSLD.HandName(hand), w ? w.GetClassName() : 'none', x ? x.name : "no legendary", x ? RSLD_Data.Rarities[clamp(RarFor(w), 0, 3)] : "-");
			}
			Console.Printf("RSLD owned: %d effects registered", fx.Size());
			return;
		}
		if (n.Left(12) == "rsld_reroll:")	// rig probe (round 2): what a drop of <effect> on the held gun's slot becomes
		{
			int s = SlotOf(p.player.ReadyWeapon);
			string eff = n.Mid(12);
			if (s < 0) return;
			int r = max(RarityFromRolls(s, eff), 0);
			string l = "";
			Name hg = RSLD_Data.BaseGun(p.player.ReadyWeapon.GetClassName());	// 3.0.5.2: the roll rule asked for the held gun
			for (int i = 0; i < 4; i++) l = l .. " " .. RSLD_Reroll.Reroll(s, r, eff, hg);
			Console.Printf("RSLD probe: a %s %s %s drop on the %s rolls as:%s (dropped by the owner: %s; fits the gun: %s)", RSLD_Data.Slots[s], RSLD_Data.Rarities[r], eff, hg, l, RSLD_Reroll.IsDropped(eff) ? "yes" : "no", RSLD_Reroll.Fits(eff, hg) ? "yes" : "no");
			return;
		}
		if (n == "rsld_loadorder")	// rig probe (round 2, item 2): whose title map, HUD and sound definitions win
		{	// (Wads.GetLumpFullPath crashed QZD 17.3 on the rig: container index + length only; the tool maps them to files)
			let li = LevelInfo.FindLevelInfo("TITLEMAP");
			Console.Printf("RSLD loadorder: TITLEMAP's MAPINFO name \"%s\"", li ? li.LevelName : "none");
			string ll = "maps/titlemap.wad|SBARINFO|SNDINFO|MAPINFO";	// never a method call on a literal (VM crash, rig round 2)
			Array<string> lumps; ll.Split(lumps, "|");
			for (int k = 0; k < lumps.Size(); k++)
			{
				string l = "";
				bool full = lumps[k].IndexOf("/") >= 0;
				int i = full ? Wads.FindLumpFullName(lumps[k], 0) : Wads.FindLump(lumps[k], 0);
				while (i >= 0)
				{
					l = l .. String.Format(" [container %d, %d bytes]", Wads.GetLumpContainer(i), Wads.GetLumpLength(i));
					i = full ? Wads.FindLumpFullName(lumps[k], i + 1) : Wads.FindLump(lumps[k], i + 1);
				}
				Console.Printf("RSLD loadorder: %s in load order (the last read last):%s", lumps[k], l);
			}
			return;
		}
		if (n == "rsld_aura")	// rig probe (round 3): LegenDoom's aura generator on the last target, as LDMonsterInit spawns it
		{
			Actor who = null;
			for (int i = probeTargets.Size() - 1; i >= 0 && !who; i--) who = probeTargets[i];
			class<Actor> c = RSLD.AC(e.Args[0] > 0 ? "LDLegendaryMonsterSoundGeneratorBoss" : "LDLegendaryMonsterSoundGenerator");
			if (!who || !c) { Console.Printf("RSLD probe: no target / no generator class"); return; }
			let g = Actor.Spawn(c, who.pos, NO_REPLACE);
			if (g) { g.master = who; Console.Printf("RSLD probe: %s on %s", g.GetClassName(), who.GetClassName()); }
			return;
		}
		if (n.Left(12) == "rsld_jingle:")	// rig probe (round 3): the pickup jingle a legendary of <effect> plays (arg 0: rarity)
		{
			RSLD_LDSounds.Jingle(p, n.Mid(12), e.Args[0]);
			return;
		}
		if (n == "rsld_auras")	// rig probe (round 3): what the aura register plays now
		{
			let g = RSLD_LDSoundReg.Get();
			int on = 0;
			for (int i = 0; i < g.gen.Size(); i++) if (g.playing[i]) on++;
			Console.Printf("RSLD probe: %d LegenDoom aura generators, %d playing LegenDoom's aura (muted %s)", g.gen.Size(), on, RSLD_LDSounds.Muted() ? "yes" : "no");
			return;
		}
		if (n == "rsld_list")
		{
			string l = "";
			for (int i = 0; i < fx.Size(); i++) l = l .. fx[i].name .. " ";
			Console.Printf("RSLD registered %d: %s", fx.Size(), l);
			return;
		}
	}

	// the held gun's own legendary let go as a pickup (2026-12-07: that gun's record, never its group's)
	void DropHeld(int pn, PlayerPawn p)
	{
		let w = p.player.ReadyWeapon;
		int s = SlotOf(w);
		let gb = RSLD_GunBind.Get(p);
		int i = (s >= 0 && gb) ? gb.Find(w.GetClassName()) : -1;
		if (i < 0) { p.A_Print("This gun has no legendary power."); return; }
		if (gb.gun[s] == gb.lgGun[i]) Capture(p, s);
		Name dg = gb.lgGun[i];
		string eff = gb.lgEff[i];
		int rar = gb.lgRar[i], lvl = gb.lgLvl[i], mtr = gb.lgMtr[i];
		let lp = RSLD_LegendaryPickup(Actor.Spawn("RSLD_LegendaryPickup", p.Vec3Angle(24, p.angle, p.height * 0.5)));
		if (!lp) return;
		lp.SetupKeep(s, rar, eff, dg);
		lp.lvl = lvl; lp.mtr = mtr;
		lp.vel = p.Vec3Angle(6, p.angle, 3) - p.pos;
		SetGunLegendary(p, dg, s, "", 0);
		if (RSLD.Debug()) Console.Printf("RSLD drop: player %d dropped %s's legendary %s", pn, dg, lp.effect);
	}

	// ================================================================ HUD
	override void RenderOverlay(RenderEvent e)
	{
		if (!ldOn) return;
		cvar on = cvar.FindCvar("rsld_screen_name");
		if (!on || !on.GetBool() || automapactive) return;
		int pn = consoleplayer;
		let w = players[pn].ReadyWeapon;
		int r, lvl;
		string eff = RSLD_GunBind.EffOf(w, r, lvl);	// 2026-12-07: the held gun's own legendary
		if (eff == "") return;
		string title = StringTable.Localize("$LD_FX_TITLE_" .. eff);
		if (title.Left(1) == "L" && title.IndexOf("_FX_") >= 0) title = eff;
		string line = String.Format("%s %s", title, w ? w.GetTag() : "");
		int col = r >= 0 ? RSLD_Data.RarityColor[r] : Font.CR_WHITE;
		int x = (320 - smallfont.StringWidth(line)) / 2;
		Screen.DrawText(smallfont, col, x, 3, line, DTA_VirtualWidth, 320, DTA_VirtualHeight, 200, DTA_KeepRatio, true);
	}

}

// Perfect's jam tokens (handler TickPlayer): read by BD22 VR's fire states; never given without LegenDoom
class RSLD_JamMain : Inventory { Default { +INVENTORY.UNDROPPABLE +INVENTORY.UNTOSSABLE +INVENTORY.UNCLEARABLE Inventory.MaxAmount 1; } }
class RSLD_JamOff : Inventory { Default { +INVENTORY.UNDROPPABLE +INVENTORY.UNTOSSABLE +INVENTORY.UNCLEARABLE Inventory.MaxAmount 1; } }

// Battlerage's attack speed on BD22 guns (handler.zs Battlerage keeps it as long as LegenDoom's own timer)
class RSLD_Haste : PowerDoubleFiringSpeed
{
	Default { Powerup.Duration 0x7FFFFFFD; +INVENTORY.NOSCREENBLINK }
}

// FindClassLoose's answers for the whole session (performance, 2026-11-27). Without the exact XMVE class name (XMVE not
// loaded, or its pk3 named otherwise) each of tables.zs's 13 "<Spawner>@<pk3>@<lump>" rows walked every actor class,
// building a string per class: about 13 walks on every map (the handler, and its rcFrom cache, are new each map), and a
// hitch whenever a monster type first appears mid-map. AllActorClasses is filled at startup and never changes, so the walk's
// answer for a name never changes either. A Service because services are the only script objects that live for the whole
// session in every scope; its class name holds no service name anything asks for.
class RSLD_ClassMemo : Service
{
	Array<String> asked;
	Array<class<Actor> > found;
}

// RSQ Wheel's LegenDoom reader asks for "RSLDP_Service" by name (docs/WHEEL_LEGENDARY_PROPOSAL.md): the name stays.
//   GetString[UI|Data]("ld_prefix", "<weapon class>")  -> "LDShotgun" (the token prefix to read that gun's legendary from),
//        "" when that gun's own legendary is not the one in LegenDoom's slot place now. 2026-12-07 (owner: "no shared
//        bullshit"): before, every gun of a slot answered the slot's prefix, so the Wheel and GunBonsai showed one gun's
//        legendary on all of its slot's guns. Now only the gun LegenDoom's place mirrors answers (the gun in hand); a gun
//        with no legendary of its own answers "" (shown plain). The local player's (a HUD's question).
//   GetString[UI|Data]("ld_legend", "<weapon class>")  -> "<rarity 0-3>|<effect>|<Upgrading level>" of that gun's own
//        legendary for the local player, "" for none: every gun's own, in hand or not (RSLD_Legend for play code)
//   GetString[UI|Data]("ld_scale", "<weapon class>")  -> "0.54": 3.0.5.1, the extra damage that gun's own legendary deals
//        at the World Tier now (ld_scale.zs, a fraction: +54%), "" for a gun with no legendary. GetDouble[UI|Data] the
//        same as a number (0 for none). The local player's (a HUD's question; play code: RSLD_Scale.OfGun)
class RSLDP_Service : Service
{
	// Prefix's answers by the class name asked (performance, 2026-11-27): GunBonsai's HUD asks for each hand's gun every
	// frame (GetStringUI) and RSQ Wheel when it reads a gun (GetStringData); with LegenDoom loaded each ask split up to 60
	// Family rows. The slot prefix depends only on the name, so it is worked out once per name; whose legendary the slot
	// holds is read each time (two lookups).
	private Map<String, String> knownPrefix;
	clearscope string Known(string weaponClass)
	{
		if (knownPrefix.CheckKey(weaponClass)) return knownPrefix.Get(weaponClass);
		string p = Prefix(weaponClass);
		knownPrefix.Insert(weaponClass, p);
		return p;
	}

	static string Prefix(string weaponClass)
	{
		if (!RSLD.On()) return "";
		string wc = weaponClass;
		if (wc.Left(8) == "RSQ_Off_") wc = wc.Mid(8);
		for (int i = 0; i < RSLD_Data.Family.Size(); i++)
		{
			Array<string> p; RSLD_Data.Family[i].Split(p, "|");
			if (p[1] ~== wc) return "LD" .. RSLD_Data.Slots[p[0].ToInt()];
		}
		return "";
	}

	clearscope static Actor Me() { return (consoleplayer >= 0 && consoleplayer < MAXPLAYERS && playeringame[consoleplayer]) ? players[consoleplayer].mo : null; }

	// the prefix only for the gun whose own legendary LegenDoom's slot place holds now
	clearscope string Mirrored(string weaponClass)
	{
		string p = Known(weaponClass);
		if (p == "") return "";
		let me = Me();
		let b = me ? RSLD_GunBind(me.FindInventory("RSLD_GunBind")) : null;
		if (!b) return p;	// nothing of ours yet: LegenDoom's own tokens, as before
		int s = RSLD_Legend.Slot(weaponClass);
		if (s < 0) return "";
		Name g = b.gun[s];
		if (g == 'None') return b.Find(weaponClass) >= 0 ? p : "";
		return RSLD_Data.BaseGun(weaponClass) == g ? p : "";
	}

	clearscope string Legend(string weaponClass)
	{
		let me = Me();
		let b = me ? RSLD_GunBind(me.FindInventory("RSLD_GunBind")) : null;
		int i = b ? b.Find(weaponClass) : -1;
		if (i < 0) return "";
		return String.Format("%d|%s|%d", b.lgRar[i], b.lgEff[i], i < b.lgLvl.Size() ? b.lgLvl[i] : 0);
	}

	// 3.0.5.1: the colour bonus of that gun's own legendary (-1: it has none)
	clearscope double Scale(string weaponClass)
	{
		let me = Me();
		let b = me ? RSLD_GunBind(me.FindInventory("RSLD_GunBind")) : null;
		int i = b ? b.Find(weaponClass) : -1;
		if (i < 0 || b.lgEff[i] == "") return -1;
		return RSLD_Scale.Bonus(b.lgRar[i]);
	}

	clearscope string Answer(string request, string arg)
	{
		if (request ~== "ld_prefix") return Mirrored(arg);
		if (request ~== "ld_legend") return Legend(arg);
		if (request ~== "ld_scale") { double v = Scale(arg); return v < 0 ? "" : String.Format("%.2f", v); }
		return "";
	}
	clearscope double AnswerD(string request, string arg) { return (request ~== "ld_scale") ? max(0, Scale(arg)) : 0; }
	override double GetDouble(String request, string stringArg, int intArg, double doubleArg, Object objectArg, Name nameArg) { return AnswerD(request, stringArg); }
	override double GetDoubleUI(String request, string stringArg, int intArg, double doubleArg, Object objectArg, Name nameArg) { return AnswerD(request, stringArg); }
	override double GetDoubleData(String request, string stringArg, int intArg, double doubleArg, Object objectArg, Name nameArg) { return AnswerD(request, stringArg); }
	override String GetString(String request, string stringArg, int intArg, double doubleArg, Object objectArg, Name nameArg) { return Answer(request, stringArg); }
	override String GetStringUI(String request, string stringArg, int intArg, double doubleArg, Object objectArg, Name nameArg) { return Answer(request, stringArg); }
	override String GetStringData(String request, string stringArg, int intArg, double doubleArg, Object objectArg, Name nameArg) { return Answer(request, stringArg); }
}

// rig probe (round 4): a hostile target that stays put: never walks (speed 0), never attacks (back to its Spawn state
// whenever it goes into its See / Missile / Melee states); its pain, its death and anything thrown at it as normal
class RSLD_ProbeHold : Thinker
{
	Actor m;
	override void Tick()
	{
		if (!m || m.health <= 0) { Destroy(); return; }
		m.speed = 0;
		if (!m.CurState) return;
		bool act = (m.SeeState && Actor.InStateSequence(m.CurState, m.SeeState)) || (m.MissileState && Actor.InStateSequence(m.CurState, m.MissileState))
			|| (m.MeleeState && Actor.InStateSequence(m.CurState, m.MeleeState));
		if (act && m.SpawnState) { m.target = null; m.SetState(m.SpawnState); }
	}
}
