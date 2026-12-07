// LD mode: legendary drops (moved in from ldl_patch pickup.zs).
// LegenDoom 3.0 drops LD<Slot>PickupLegendary; its own randomizer (LD<Slot>RandomLegendary, LegenDoom's balance and
// compat checks) rolls the rarity and the effect into the pickup's inventory within two tics. RSLD_Converter waits for
// those tokens, then swaps the LegenDoom sprite pickup for RSLD_LegendaryPickup, which looks like the BD22 VR gun
// (its own spawn sprite, so BD_VoxelPack's voxel when there is one), glows in LegenDoom's rarity effect, carries the
// same tokens, and on touch hands over the BD22 VR gun it shows (unless the player has that gun) plus the tokens.

class RSLD_Converter : Thinker
{
	Inventory src;
	int slot, tics;
	bool dropped;	// the player's own legendary, let go (never suppressed)

	static void Watch(Inventory ldPickup, int slot, bool dropped = false)
	{
		let c = new("RSLD_Converter");
		c.src = ldPickup; c.slot = slot; c.tics = 0; c.dropped = dropped;
	}

	override void Tick()
	{
		if (!src || src.Owner) { Destroy(); return; }
		tics++;
		string s = RSLD_Data.Slots[slot];
		int rarity = -1;
		for (int r = 0; r < 4; r++)
		{
			class<Inventory> rc = "LD" .. s .. "Legendary" .. RSLD_Data.Rarities[r];
			if (rc && src.CountInv(rc) > 0) rarity = r;
		}
		string eff = RSLD_Reroll.EffectOf(src, slot);
		if ((rarity < 0 || eff == "") && tics < 12) return;	// LegenDoom rolls in 1-2 tics
		vector3 at = src.pos, v = src.vel;
		// Bossfights the only source (handler.zs BossfightOnly): a monster's legendary weapon from outside one drops nothing
		if (!dropped && RSLD_Handler.BossfightOnly())
		{
			let hb = RSLD_Handler(EventHandler.Find("RSLD_Handler"));
			int from = hb ? hb.DropFromBossfight(at) : -1;
			// WHO DROPS A LEGENDARY WEAPON (2.0.4m, owner 11-12 14:11: "legendary weapons: only dropped by
			// boostedlegendarydormantchampions and miniboss, not thralls"): the Bossfight's MINIBOSS, and any monster
			// that is a LegenDoom legendary and a Champion outside a Bossfight (handler.zs, hb.dropDown). A thrall's, and any other monster's, drops nothing.
			// 2.0.4x (owner 11-13: "i am getting legendary drops literally all the time, at map start, on revive, on killing
			// a dormant boosted legendary champion. remember we are changing their drop rate"): a legendary champion outside a
			// miniboss fight drops nothing unless Legendary Champions Drop is on (rsld_champion_drops, off). The miniboss's
			// drop is unchanged.
			cvar cdc = cvar.FindCvar("rsld_champion_drops");
			bool down = hb && hb.dropDown > 0 && from >= 0 && cdc && cdc.GetBool();
			bool boss = from == 1 && hb.dropBoss != 0;
			// 2.0.6b (owner 2026-11-25: "LITERALLY JUST STARTED WHY THE FUCK IS A LEGENDARY JUST SITTING THERE"): one no death
			// matched (a map's weapon, a start item, anything not a monster's drop) is not kept either: Boss fights only
			if (from < 0 || from == 0 && !down || from == 1 && !boss && !down)
			{
				if (RSLD.Debug()) Console.Printf("RSLD drop: %s suppressed (%s)", src.GetClassName(), from == 1 ? "a thrall's" : from < 0 ? "no monster dropped it" : "not the miniboss's nor a legendary champion's");
				src.Destroy();
				Destroy();
				return;
			}
			// 2.0.4y: the Boss's own drop when RSQ Miniboss dropped a kiosk in its place (RSLD_KioskService "kiosk.take",
			// kiosk.zs): not made. Without that call, as before.
			if (boss && !down && hb.KioskTook(hb.dropX, hb.dropY))
			{
				if (RSLD.Debug()) Console.Printf("RSLD drop: %s suppressed (the miniboss's: a kiosk took its place)", src.GetClassName());
				src.Destroy();
				Destroy();
				return;
			}
			if (RSLD.Debug()) Console.Printf("RSLD drop: %s kept (%s)", src.GetClassName(), down ? "a boosted legendary dormant champion's" : boss ? "the miniboss's" : "no legendary death matched");
			// the rarity is rolled here (RSLD_Reroll.TierRarity): the miniboss by the fight's tier, a DOWN target by the step
			// of the bar it died in, with an effect LegenDoom rolls at that rarity on this slot. None carried: as it was.
			cvar tw = cvar.FindCvar("rsld_tier_rarity");
			if ((boss || down) && rarity >= 0 && (!tw || tw.GetBool()))
			{
				int nr = down ? RSLD_Reroll.TierRarity(hb.dropDown, false) : RSLD_Reroll.TierRarity(hb.dropTier, true);
				string ne = nr == rarity ? eff : RSLD_Reroll.PickAt(slot, nr);
				if (RSLD.Debug()) Console.Printf("RSLD drop: %s rolls %s (LegenDoom rolled %s)%s", down ? String.Format("legendary champion, row %d,", hb.dropDown) : String.Format("miniboss, tier %d,", hb.dropTier), RSLD_Data.Rarities[nr], RSLD_Data.Rarities[rarity], ne == "" ? ": no effect carried at that rarity on this slot, kept as it was" : "");
				if (ne != "") { rarity = nr; eff = ne; }
			}
		}
		// LegenDoom tossed it from (0,0) + 4 because the monster actor was gone (handler.zs WorldThingDied)
		if (abs(src.pos.x) < 64 && abs(src.pos.y) < 64)
		{
			let h = RSLD_Handler(EventHandler.Find("RSLD_Handler"));
			if (h && h.DeathSpot())
			{
				vector3 d = h.spot;
				if (RSLD.Debug()) Console.Printf("RSLD drop: %s was at the map origin (%.0f,%.0f), moved to the legendary's death spot (%.0f,%.0f)", src.GetClassName(), src.pos.x, src.pos.y, d.x, d.y);
				at = d; v = (frandom(-2, 2), frandom(-2, 2), 4);
			}
		}
		let p = RSLD_LegendaryPickup(Actor.Spawn("RSLD_LegendaryPickup", at));
		if (p)
		{
			p.vel = v; p.angle = src.angle;
			p.Setup(slot, rarity, eff);
			if (RSLD.Debug()) Console.Printf("RSLD drop: %s -> RSLD_LegendaryPickup slot %s rarity %s effect %s, the gun %s", src.GetClassName(), s, rarity >= 0 ? RSLD_Data.Rarities[rarity] : "none", p.effect, p.gun);
		}
		src.Destroy();
		Destroy();
	}
}

class RSLD_LegendaryPickup : Inventory
{
	int slot, rarity, glow, pickupDelay;
	string effect;
	class<Weapon> look;
	Name gun;	// 2.0.5p: the gun this legendary is (RSLD_Data.PickDropGun), its power bound to it once taken
	bool landed;
	int lvl, mtr;	// 2026-12-07: Upgrading's level and meter, kept by a legendary the player dropped
	bool replace;	// 2026-12-07: taking it replaces the gun's own legendary (RSLD_Legend.Give: a bought one); else a gun that
					// has one already leaves it lying (LegenDoom's one legendary per weapon)

	Default
	{
		Radius 16;
		Height 16;
		Inventory.PickupMessage "";
		+INVENTORY.NEVERRESPAWN
		+DROPPED
		+NOTIMEFREEZE
		+DONTGIB
		Tag "Legendary weapon";
	}

	// effect "" = keep what the source carried; the tokens go into this pickup's own inventory, as LegenDoom's do
	void Setup(int s, int r, string eff, bool keep = false, Name g = 'None')
	{
		slot = s; rarity = r;
		gun = g != 'None' ? g : RSLD_Data.PickDropGun(s);
		// the Silvergun stands in for the pistol with "Silvergun Replaces Pistol" (GiveClassFor)
		if (gun == 'BrutalPistol') { class<Weapon> m = RSLD_Handler.GiveClassFor(2, null); if (m) gun = m.GetClassName(); }
		effect = keep ? eff : RSLD_NewFx.Maybe(s, r, RSLD_Reroll.Reroll(s, r, eff, gun));	// L3: or one of BD22 VR's own effects (new_fx.zs); 3.0.5.2: the roll rule asked for THIS gun (RSLD_Reroll.CanRoll)
		string sn = RSLD_Data.Slots[s];
		GiveTok("LD" .. sn .. "EffectActive");
		if (r >= 0) GiveTok("LD" .. sn .. "Legendary" .. RSLD_Data.Rarities[r]);
		if (effect != "") GiveTok("LD" .. sn .. "Effect_" .. effect);
		look = (class<Weapon>)(RSLD.AC(gun));
		if (!look) look = RSLD_Handler.GiveClassFor(s, null);
		if (look)
		{
			let d = GetDefaultByType(look);
			if (d.SpawnState) { sprite = d.SpawnState.sprite; frame = d.SpawnState.frame; }
			scale = d.scale;
		}
		bSPECIAL = pickupDelay <= 0;
	}

	// a legendary the player dropped: kept as it was, and not picked straight back up
	void SetupKeep(int s, int r, string eff, Name g = 'None')
	{
		pickupDelay = 35;
		Setup(s, r, eff, true, g);
	}

	void GiveTok(string n)
	{
		class<Inventory> c = n;
		if (!c) return;
		let i = Inventory(Spawn(c));
		if (!i) return;
		i.Amount = 1;
		i.AttachToOwner(self);	// held by the pickup like LegenDoom's +INVENTORY.TRANSFER pickups hold theirs
	}

	override void Tick()
	{
		Super.Tick();
		if (pickupDelay > 0 && --pickupDelay == 0) bSPECIAL = true;
		if (!look || rarity < 0) return;
		// LegenDoom's glow: LDLegendary<Rarity>PickupEffect spawned with this pickup's sprite frame (BaseWeaponPickups.dec)
		if (++glow % 3) return;
		cvar gp = cvar.FindCvar("LD_glowingpickups");
		if (gp && gp.GetInt() == 0) return;
		class<Actor> fx = "LDLegendary" .. RSLD_Data.Rarities[rarity] .. "PickupEffect";
		if (!fx) return;
		// LegenDoom spawns it with A_SpawnItemEx, which gives it the pickup's angle; a voxel (BD_VoxelPack) is drawn turned
		// by its actor's angle, so without the angle the ghost lay at angle 0 across a pickup dropped at any other angle
		// (owner 11-05 00:23: "the ghost voxel is perpendicular with the real pickup voxel")
		let g = Spawn(fx, pos);
		if (g) { g.sprite = sprite; g.frame = frame; g.scale = scale; g.angle = angle; g.pitch = pitch; g.roll = roll; }
	}

	override bool TryPickup(in out Actor toucher)
	{
		if (!toucher || !toucher.player) return false;
		string sn = RSLD_Data.Slots[slot];
		let pp = PlayerPawn(toucher);
		let hk = RSLD.H();
		// 2026-12-07 (owner: "every gun can carry a legendoom effect"): one legendary per GUN. LegenDoom's own tokens that sit
		// on no gun are given to one first (RSLD_Handler.Migrate), so this one never wipes them.
		if (hk && pp) hk.Migrate(pp);
		let bind = RSLD_GunBind.Get(toucher, true);
		if (bind && bind.Find(gun) >= 0 && !replace)
		{
			// LegenDoom: one legendary per weapon; it shows the name and leaves the pickup ($LD_WEP_PICKUP_NAME_FAIL_<slot>)
			class<Inventory> cd = (class<Inventory>)(RSLD.AC("LDWeaponDisplayCooldown"));
			if (!cd || toucher.CountInv(cd) == 0)
			{
				if (cd) toucher.GiveInventory(cd, 1);
				toucher.A_Print(StringTable.Localize("$LD_WEP_PICKUP_NAME_FAIL_" .. sn), 2, "CONFONT");
			}
			return false;
		}
		// the gun it shows, unless the player has that gun already (or its Purist/Dual copy); the power then works on
		// every gun of the slot's family. Owning only a stand-in (the Rifle for the Minigun) no longer withholds it.
		// 2.0.5p: the gun it is, unless the player has it or one of its copies; its power is bound to that gun
		class<Weapon> give = look;
		bool owns = false;
		if (give) for (let it = toucher.Inv; it; it = it.Inv) if (Weapon(it) && RSLD_Data.SameGun(it.GetClassName(), gun)) { owns = true; break; }
		if (give && !owns) toucher.GiveInventory(give, 1);
		// kept as this gun's own legendary, and in LegenDoom's slot place for 4 s (its pickup screen shows it; then the gun
		// in hand is mirrored there again)
		if (hk && pp && effect != "") hk.SetGunLegendary(pp, gun, slot, effect, rarity, 140, lvl, mtr);
		class<Inventory> unlock = "LD" .. sn .. "_Unlock";
		if (unlock) toucher.GiveInventory(unlock, 1);
		// LegenDoom's pickup screen (EffectScreen: name, icons, description) and its delayed effects (Scrambling)
		class<Inventory> disp = "LD" .. sn .. "LegendaryEffectDisplay";
		if (RSLD_NewFx.IsNew(effect)) RSLD_NewFx.Announce(toucher, gun, effect, rarity);	// L3: BD22 VR's own effect: LegenDoom's screen has no page for it (it prints "fuck it broke"); named by new_fx.zs
		else if (disp) toucher.GiveInventory(disp, 1);
		toucher.ACS_NamedExecuteAlways("LDWeaponPickupEffectActivation", 0);
		RSLD_LDSounds.Jingle(toucher, effect, rarity);	// round 3: LegenDoom's jingle, behind rsld_mute_ld_sounds (ldsounds.zs)
		toucher.A_StartSound("misc/w_pkup", CHAN_ITEM);
		if (RSLD.Debug()) Console.Printf("RSLD pickup: %s took legendary %s %s (%s): the gun %s%s, its power bound to it", toucher.GetClassName(), sn, effect, rarity >= 0 ? RSLD_Data.Rarities[rarity] : "none", gun, owns ? " (already owned)" : " (given)");
		GoAwayAndDie();
		return true;
	}

	States
	{
	Spawn:
		TNT1 A -1;	// Setup() sets the BD22 gun's sprite/frame; a -1 state never resets it
		Stop;
	}
}

// the effect a LegenDoom pickup carries, and the re-roll of effects the LD mode does not carry yet
class RSLD_Reroll play
{
	static string EffectOf(Actor a, int s)
	{
		if (!a || s < 0) return "";
		string pre = RSLD_Data.EffectPrefix[s];	// "LD" .. Slots[s] .. "Effect_"
		int n = pre.Length();
		for (let i = a.Inv; i; i = i.Inv)
		{
			string c = i.GetClassName();
			if (int(c.Length()) > n && c.Left(n) ~== pre) return c.Mid(n);
		}
		return "";
	}

	// effects the owner dropped: they never roll (always re-rolled, whatever rsld_reroll says)
	static bool IsDropped(string e)	// owner 2026-11-06 round 2: Favoured (a static function cannot read a static array on QZD 17.3)
	{
		// 2.0.5n (owner 11-24: "dualweild seems like a pointless legendary in a vr game"): DualWield never rolls either.
		// 3.0.5.2 (owner 2026-12-07, effects audit): Quartermaster only shares ammo pickups with other players, so it does
		// nothing in single player: it never rolls either (EFFECTS_STATUS.md)
		string dl = "Favoured|DualWield|Quartermaster";	// a method call on a string literal crashed the VM (rig, round 2)
		Array<string> l; dl.Split(l, "|");
		for (int i = 0; i < l.Size(); i++) if (l[i] ~== e) return true;
		return false;
	}

	static bool Carried(string e)
	{
		if (IsDropped(e)) return false;
		if (e ~== "Slug")	// 2.0.5n (owner 11-24: "Re-roll it"): with Slug Legendary: Primary Fire Only off, Slug is not applied, so it is re-rolled
		{
			cvar sc = cvar.FindCvar("rsld_slug_primary");
			if (sc && !sc.GetBool()) return false;
		}
		let h = RSLD.H();
		return h && h.FindFx(e) != null;
	}

	// THE ROLL RULE (3.0.5.2, owner 2026-12-07 after the effects audit, EFFECTS_STATUS.md "Owner decisions"): may effect e be
	// rolled onto gun g? EVERY roller asks this one function: a drop (RSLD_LegendaryPickup.Setup, RSLD_Converter through
	// PickAt), the Boss kiosk's offers, raises and sales (kiosk.zs Roll / RollGun / Raise / Give), and LegenDoom's own tokens
	// given to a gun (RSLD_Handler.Migrate, gun part only: Fits). g 'None': the gun is not chosen yet (a slot-only roll); the
	// gun part is asked again once it is (Setup re-rolls, Give picks a gun it fits).
	static bool CanRoll(string e, Name g = 'None')
	{
		return Carried(e) && Fits(e, g);
	}
	// the gun part of the rule. Pure (no RNG, no player): every machine answers the same.
	//  - Energetic (twice the BFG ball's rays) only on the BFG 9000: the other BFG-slot guns (BFG 10k, Nuke Launcher, Unmaker,
	//    Hellish Missile Launcher) fire no ball with rays.
	//  - the RailGun fires rails, not plasma balls: the Plasma Rifle slot's projectile effects never land on it (the owner:
	//    "rework rails later").
	static bool Fits(string e, Name g)
	{
		if (g == 'None' || e == "") return true;
		Name base = RSLD_Data.BaseGun(g);	// its Purist / Dual / off-hand copies read as the gun
		string k = "|" .. e .. "|";
		k = k.MakeLower();
		if (k == "|energetic|") return base == 'BIG_FUCKING_GUN';
		if (base == 'RailGun')
		{
			string rails = "|blastwave|cursed|explosive|heavy|shortrange|triplethreat|twinshot|accelerator|bouncy|cluster|concentrating|hyper|illuminating|irradiated|mysterious|penetrating|proximity|redirecting|seeker|sluggish|spamtastic|spreadfire|suppression|tricky|vacuum|waveform|";
			if (rails.IndexOf(k) >= 0) return false;
		}
		return true;
	}

	// keep e if the LD mode carries it (an RSLD_Fx_<e> class exists); else one it carries from LegenDoom's own roll
	// list for that slot and rarity (tables.zs Rolls, parsed from LD<Slot>RandomLegendary). Option rsld_reroll.
	// A BOSSFIGHT DROP'S RARITY (2.0.4k; the owner's numbers 2.0.4l, 11-12 05:50), weights Common / Uncommon / Rare / Epic:
	//   a BOOSTED LEGENDARY DORMANT CHAMPION (a legendary that is a Champion, outside a Bossfight):  85 / 12 / 2 / 1;
	//   when it is also RSQ SlowMo's DOWN target, by the step of the bar it died in:  that row the bottom third,
	//   75 / 20 / 3 / 2 the middle,  65 / 35 / 6 / 4 the top (2.0.4m: these were on the thralls, who drop nothing now)
	//   the MINIBOSS:  50 / 30 / 15 / 5 "to start" (the first tier); each tier above it multiplies rarity r's weight by
	//   1 + 0.5 r, as 2.0.4k eased it (my numbers past the first tier: the owner gave the start only)
	static int TierRarity(int tier, bool boss)
	{
		static const double W_THRALL[] = { 85, 12, 2, 1,  75, 20, 3, 2,  65, 35, 6, 4 };
		static const double W_BOSS[] = { 50, 30, 15, 5 };
		double w[4]; double tot = 0;
		int row = clamp(tier, 1, 3) - 1;
		for (int r = 0; r < 4; r++)
		{
			w[r] = boss ? W_BOSS[r] * (1.0 + 0.5 * r * max(0, tier - 1)) : W_THRALL[row * 4 + r];
			tot += w[r];
		}
		double x = frandom(0, tot);
		for (int r = 0; r < 4; r++) { if (x < w[r]) return r; x -= w[r]; }
		return 0;
	}
	// an effect LegenDoom rolls on slot s at rarity r that may roll on gun g (CanRoll); "" none. One random() call when the
	// pool has any (as before 3.0.5.2), none when it is empty
	static string PickAt(int s, int r, Name g = 'None')
	{
		if (s < 0 || s > 8 || r < 0 || r > 3) return "";
		Array<string> pool;
		string key = RSLD_Data.Slots[s] .. "|" .. RSLD_Data.Rarities[r] .. "|";
		for (int i = 0; i < RSLD_Tables.Rolls.Size(); i++)
		{
			string row = RSLD_Tables.Rolls[i];
			if (row.Left(key.Length()) != key) continue;
			string eff = row.Mid(key.Length());
			if (CanRoll(eff, g)) pool.Push(eff);
		}
		return pool.Size() ? pool[random(0, pool.Size() - 1)] : "";
	}

	// e kept when it may roll on gun g (CanRoll), else one that may from the same slot and rarity (PickAt). r < 0 (no
	// rarity carried): kept as before, unless the gun part says no; then re-rolled at the rarity LegenDoom rolls e at
	static string Reroll(int s, int r, string e, Name g = 'None')
	{
		if (CanRoll(e, g)) return e;
		if (r < 0)
		{
			if (Fits(e, g)) return e;
			r = RSLD_Handler.RarityFromRolls(s, e);
			if (r < 0) return e;
		}
		// 2.0.5n: the rsld_reroll row is gone (it changed nothing): an effect that is not applied is always re-rolled
		string pick = PickAt(s, r, g);
		if (pick == "") return e;
		if (RSLD.Debug()) Console.Printf("RSLD reroll: %s %s %s -> %s%s", RSLD_Data.Slots[s], RSLD_Data.Rarities[r], e, pick, g != 'None' ? " (on the " .. g .. ")" : "");
		return pick;
	}
}

// EVERY GUN ITS OWN LEGENDARY (2.0.5q, owner 2026-11-24 19:04: hold a Legendary MG42 and a Legendary Minigun at once;
// made whole 2026-12-07, owner: "every gun can carry a legendoom effect, no shared bullshit like now").
// LegenDoom keeps a legendary in tokens on the player under one of its nine weapons (LD<Slot>EffectActive,
// LD<Slot>Legendary<Rarity>, LD<Slot>Effect_<Name>, Upgrading's LD<Slot>UpgradeLevel / UpgradeMeter), one at a time.
// THIS is the truth instead: one record per gun (lg*: the gun as RSLD_Data.BaseGun names it, so its Purist / Dual /
// off-hand copies share it; its slot, rarity, effect, and Upgrading's level and meter), saved with the game as this item.
// Each hand's gun fires with ITS OWN record (RSLD_Handler.FxFor); LegenDoom's nine places only mirror the guns in hand
// (RSLD_Handler.SyncLegends / Project: main hand first, then the off hand; a slot keeps the last one put there while no
// gun of its group is in hand), so LegenDoom's info screen, pickup screen and token readers see the gun you hold.
// gun[s]: whose record LegenDoom's slot s mirrors now ('None': nothing of ours; tokens there are LegenDoom's own, and
// RSLD_Handler.Migrate gives them to a gun of that slot within 17 tics).
class RSLD_GunBind : Inventory
{
	Name gun[9];
	Array<Name> lgGun;
	Array<int> lgSlot, lgRar;
	Array<String> lgEff;
	Array<int> lgLvl, lgMtr;	// 2026-12-07: Upgrading's level and meter, per gun (a save from before has none: Norm)
	Default { Inventory.MaxAmount 1; +INVENTORY.UNDROPPABLE; +INVENTORY.UNTOSSABLE; +INVENTORY.QUIET; +INVENTORY.PERSISTENTPOWER }
	static RSLD_GunBind Get(Actor who, bool make = false)
	{
		if (!who) return null;
		let b = RSLD_GunBind(who.FindInventory("RSLD_GunBind"));
		if (!b && make) { who.GiveInventory("RSLD_GunBind", 1); b = RSLD_GunBind(who.FindInventory("RSLD_GunBind")); }
		if (b) b.Norm();
		return b;
	}
	// a save from before 2026-12-07 has records but no level / meter arrays
	void Norm()
	{
		while (lgLvl.Size() < lgGun.Size()) lgLvl.Push(0);
		while (lgMtr.Size() < lgGun.Size()) lgMtr.Push(0);
	}
	static void Set(Actor who, int s, Name g)
	{
		if (!who || s < 0 || s > 8) return;
		let b = Get(who, g != 'None');
		if (b) b.gun[s] = g;
	}
	clearscope static Name Of(Actor who, int s)
	{
		if (!who || s < 0 || s > 8) return 'None';
		let b = RSLD_GunBind(who.FindInventory("RSLD_GunBind"));
		return b ? b.gun[s] : 'None';
	}
	// the stored legendary of this gun (any copy of it), or -1
	clearscope int Find(Name g)
	{
		Name base = RSLD_Data.BaseGun(g);
		for (int i = 0; i < lgGun.Size(); i++) if (lgGun[i] == base) return i;
		return -1;
	}
	int Add(Name g, int s, int r, String e, int lvl = 0, int mtr = 0)
	{
		Norm();
		Name base = RSLD_Data.BaseGun(g);
		int i = Find(base);
		if (i < 0) { lgGun.Push(base); lgSlot.Push(s); lgRar.Push(r); lgEff.Push(e); lgLvl.Push(lvl); lgMtr.Push(mtr); return lgGun.Size() - 1; }
		lgSlot[i] = s; lgRar[i] = r; lgEff[i] = e; lgLvl[i] = lvl; lgMtr[i] = mtr;
		return i;
	}
	void Remove(Name g)
	{
		Norm();
		int i = Find(g);
		if (i < 0) return;
		lgGun.Delete(i); lgSlot.Delete(i); lgRar.Delete(i); lgEff.Delete(i); lgLvl.Delete(i); lgMtr.Delete(i);
	}
	// does this weapon carry a legendary of its own? (2026-12-07: only its own record; the whole group never shares one)
	clearscope static bool Carries(Weapon w, int s)
	{
		if (!w || s < 0 || !w.Owner) return false;
		let b = RSLD_GunBind(w.Owner.FindInventory("RSLD_GunBind"));
		return b && b.Find(w.GetClassName()) >= 0;
	}
	// the weapon's own record: effect "" and rarity -1 when it has none
	clearscope static String EffOf(Weapon w, out int rar, out int lvl)
	{
		rar = -1; lvl = 0;
		if (!w || !w.Owner) return "";
		let b = RSLD_GunBind(w.Owner.FindInventory("RSLD_GunBind"));
		int i = b ? b.Find(w.GetClassName()) : -1;
		if (i < 0) return "";
		rar = b.lgRar[i];
		lvl = i < b.lgLvl.Size() ? b.lgLvl[i] : 0;
		return b.lgEff[i];
	}
	// does who carry gun g (or one of its copies)?
	clearscope static bool OwnsGun(Actor who, Name g)
	{
		if (!who) return false;
		for (let it = who.Inv; it; it = it.Inv) if (Weapon(it) && RSLD_Data.SameGun(it.GetClassName(), g)) return true;
		return false;
	}
}
