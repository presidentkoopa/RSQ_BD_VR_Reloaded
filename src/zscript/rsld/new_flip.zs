// FLIPPING (BD22 VR's own, Epic; NEW_EFFECTS.md 10): toss a coin up with your free hand beside the gun; shoot the coin
// and the shot bounces off it to the nearest enemy for 2x (4x through a second coin).
// THE TOSS (VR only: it is a hand gesture). The off hand is FREE (empty hands or the free fist, RSQ_Hands; no gun, no
// trigger or alt pressed, not steadying the gun) and starts beside the gun hand (within 12 units, ~35 cm). It rises
// against the gun hand (the off hand's height minus the gun hand's: raising both hands to aim is not a toss) by 2.4+ units
// over 3 tics (0.8 a tic, about 1 m/s), on average slower than RSQ Melee's slowest punch (rsqml_punch_min_speed, 2 m/s), so no punch, uppercut
// or shove can be read from it and it reads none of theirs. It stands down while RSQ Distance Grab holds anything
// ("hold.full"), RSQ Melee's Guard is up or its Headlock has the off grip ("guard", "headlock.claim"), or RSQ Grapple's hook
// is busy ("g2.mode"); every RSQ mod's off-hand move is a button (trigger, grip, Grapple's) or a fast swing, and the toss
// is neither. RSQ Grenade stands down for BD22 VR's own grenade, so it is never live here. 15 tics between tosses; 2
// coins at once (a third takes the oldest's place).
// THE COIN flies up 5.5 a tic with the hand's own sideways motion, under a quarter of Doom's gravity (about 1.2 s in the
// air, 1.5 m up), spinning gold; it lands and fades.
// THE SHOT: a pellet of this gun whose line (from the drawn muzzle, the way the barrel points) passes within 10 units of a
// coin, with nothing in between, does not go on: it bounces off the coin -- to the player's other coin in the air first
// if there is one within 640 that it can see (x2 again), then to the nearest hostile monster within 1024 that the last
// coin can see, for 2x its damage (4x through two coins). A gold tracer shows every leg. No monster: the coin just bursts.
// Cost: per tic while held, two hand positions (no trace); per pellet only while a coin is up, a line test per coin.
class RSLD_Fx_Flipping : RSLD_Effect
{
	const NEAR_GUN = 12.0;
	const UP_MIN = 0.8;
	const COOLDOWN = 15;
	const MAXCOINS = 2;
	const COIN_TOL = 10.0;
	const CHAIN_RANGE = 640;
	const SHOT_RANGE = 1024;
	Array<RSLD3_Coin> coins;
	Vector3 offHist[MAXPLAYERS * 4], gunHist[MAXPLAYERS * 4];
	int prevTic[MAXPLAYERS], freeSince[MAXPLAYERS], lastFlip[MAXPLAYERS];
	TextureID gold, white;
	RSLD3_Barrel b;

	override void Init() { gold = RSLD3_Gfx.Tex("R3PGA0"); white = RSLD3_Gfx.Tex("R3PWA0"); b = new("RSLD3_Barrel"); }

	static bool OffFree(PlayerPawn mo)
	{
		let ow = mo.player.OffhandWeapon;
		if (ow && !(ow is "RSQ_Hands")) return false;
		if (mo.player.cmd.buttons & (BT_OFFHANDATTACK | BT_OFFHANDALTATTACK)) return false;
		return !RSVR_VRHand.Steadied(mo);
	}

	// another mod has the off hand (asked by name only when a toss is read, never every tic)
	static bool OthersHaveIt(PlayerPawn mo)
	{
		let dg = RSVR_Lookup.Find("RSQDG_ThrowService").Next();
		if (dg && (dg.GetInt("hold.full", "", 0, 0, mo) == 1 || dg.GetInt("hold.full", "", 1, 0, mo) == 1)) return true;
		let ml = RSVR_Lookup.Find("RSQML_Service").Next();
		if (ml && (ml.GetInt("guard", "", 0, 0, mo) > 0 || ml.GetInt("headlock.claim", "", 0, 0, mo) == 1)) return true;
		let gr = RSVR_Lookup.Find("RSQGR_Service").Next();
		return gr && gr.GetInt("g2.mode", "", 0, 0, mo) > 0;
	}

	// RSQ Melee's slowest punch, in map units a tic (its Punch Min Speed, 2 m/s when Melee is not loaded)
	static double PunchMin(double vu)
	{
		cvar c = cvar.FindCvar("rsqml_punch_min_speed");
		double ms = c ? c.GetFloat() : 2.0;
		return max(0.5, ms) * vu / 35.0;
	}

	override void WhileHeld(RSLD_Held c)
	{
		let mo = c.mo;
		int pn = c.pn;
		if (c.hand != RSLD.MAIN || !RSVR_VRHand.InVR(mo)) return;
		Vector3 off = RSVR_VRHand.OffPos(mo), gun = RSVR_VRHand.HandPos(mo);
		// the last 4 tics of both hands (a headset pose can arrive a tic late: the toss is read over 3 tics, not 1)
		if (prevTic[pn] != level.maptime - 1) for (int i = 0; i < 4; i++) { offHist[pn * 4 + i] = off; gunHist[pn * 4 + i] = gun; }
		int slot = level.maptime & 3, old = (slot + 1) & 3;	// now, and 3 tics ago
		offHist[pn * 4 + slot] = off; gunHist[pn * 4 + slot] = gun;
		prevTic[pn] = level.maptime;
		if (!OffFree(mo)) { freeSince[pn] = level.maptime + 1; return; }
		if (level.maptime - freeSince[pn] < 3 || level.maptime - lastFlip[pn] < COOLDOWN) return;	// 3 tics of a free hand to read
		Vector3 o3 = offHist[pn * 4 + old], g3 = gunHist[pn * 4 + old];
		if ((o3 - g3).Length() > NEAR_GUN) return;	// it starts beside the gun
		double ps = mo.Level.pixelstretch;
		if (ps <= 0) ps = 1.2;
		let cv = CVar.FindCVar('vr_vunits_per_meter');
		double vu = cv && cv.GetFloat() > 0 ? cv.GetFloat() : 34;
		Vector3 d = off - o3;
		double rel = d.z - (gun.z - g3.z);	// raising both hands to aim is not a toss
		double speed = (d.x, d.y, d.z * ps).Length() / 3.0;	// its average, map units a tic, heights unsquashed
		if (rel < UP_MIN * 3 || speed >= PunchMin(vu)) return;
		// and no single tic of it faster than two tics of a punch (a pose that came a tic late shows two tics' motion at once;
		// a swing that only looks slow on average because the window caught its end is still a swing)
		for (int i = 0; i < 3; i++)
		{
			Vector3 st = offHist[pn * 4 + ((slot - i) & 3)] - offHist[pn * 4 + ((slot - i - 1) & 3)];
			if ((st.x, st.y, st.z * ps).Length() >= 2 * PunchMin(vu)) return;
		}
		if (OthersHaveIt(mo)) { lastFlip[pn] = level.maptime; Log("toss read, but another mod has the off hand: no coin"); return; }
		Toss(mo, pn, off, d / 3.0, rel / 3.0, speed);
	}

	void Toss(PlayerPawn mo, int pn, Vector3 at, Vector3 handVel, double rel, double speed)
	{
		lastFlip[pn] = level.maptime;
		int mine = 0;
		for (int i = coins.Size() - 1; i >= 0; i--) if (!coins[i]) coins.Delete(i); else if (coins[i].pn == pn) mine++;
		for (int i = 0; i < coins.Size() && mine >= MAXCOINS; i++) if (coins[i].pn == pn) { coins[i].Destroy(); coins.Delete(i); mine--; break; }
		let cn = RSLD3_Coin(Actor.Spawn("RSLD3_Coin", at + (0, 0, 2)));
		if (!cn) return;
		cn.pn = pn; cn.mo = mo;
		cn.vel = (handVel.x * 1.2, handVel.y * 1.2, 5.5);
		coins.Push(cn);
		mo.A_StartSound("misc/i_pkup", CHAN_AUTO, CHANF_OVERLAP, 0.6);
		Log(String.Format("coin tossed from the off hand (rose %.1f a tic against the gun hand, %.1f a tic in all)", rel, speed));
	}

	// a coin made by the rig probe, hanging still at a point for `hang` tics
	RSLD3_Coin ProbeCoin(PlayerPawn mo, Vector3 at, int hang)
	{
		let cn = RSLD3_Coin(Actor.Spawn("RSLD3_Coin", at));
		if (!cn) return null;
		cn.pn = mo.PlayerNumber(); cn.mo = mo; cn.hang = hang;
		coins.Push(cn);
		return cn;
	}

	override bool OnPellet(RSLD_Shot s, RSLD_Pellet p)
	{
		let mo = s.mo;
		bool any = false;
		for (int i = coins.Size() - 1; i >= 0; i--) { if (!coins[i]) coins.Delete(i); else if (coins[i].pn == s.pn) any = true; }
		if (!any || !mo || !RSLD3_Barrel.Get(mo, s.hand, b)) return false;
		// where this pellet goes: VR, through the controller (AttackDir / OffhandDir), as the engine aims it
		double ps = mo.Level.pixelstretch;
		if (ps <= 0) ps = 1.2;
		Vector3 v;
		if (b.vr)
		{
			Vector3 ap = s.hand == RSLD.OFF ? mo.OffhandDir(mo, p.angle, p.pitch) : mo.AttackDir(mo, p.angle, p.pitch);
			double cp = cos(ap.y);
			v = (cp * cos(ap.x), cp * sin(ap.x), -sin(ap.y) * ps);
		}
		else { double cp = cos(p.pitch); v = (cp * cos(p.angle), cp * sin(p.angle), -sin(p.pitch)); }
		double vl = v.Length();
		if (vl <= 0) return false;
		v /= vl;
		RSLD3_Coin hitCoin; double bestT = SHOT_RANGE;
		for (int i = 0; i < coins.Size(); i++)
		{
			let cn = coins[i];
			if (cn.pn != s.pn || cn.used) continue;
			Vector3 w = cn.pos - b.tip;
			double t = w dot v;
			if (t <= 0 || t >= bestT) continue;
			if ((w - v * t).Length() > COIN_TOL) continue;
			hitCoin = cn; bestT = t;
		}
		if (!hitCoin) return false;
		// nothing between the muzzle and the coin (a monster or a wall in front takes the shot as usual)
		FLineTraceData tr;
		mo.LineTrace(VectorAngle(v.x, v.y), bestT, -asin(clamp(v.z, -1, 1)), TRF_ABSPOSITION, b.tip.z, b.tip.x, b.tip.y, tr);
		if (tr.HitType != TRACE_HitNone && tr.Distance < bestT - 6) return false;
		Ricochet(s, p, hitCoin);
		return true;	// the pellet ends at the coin
	}

	void Ricochet(RSLD_Shot s, RSLD_Pellet p, RSLD3_Coin first)
	{
		let mo = s.mo;
		RSLD3_Gfx.Line(b.tip, first.pos, gold, 2.5, 6, 6, 0.8);
		RSLD3_Coin cur = first;
		cur.used = true;
		double mult = 2;
		int legs = 1;
		// another coin of his in the air: the shot goes there first
		RSLD3_Coin next; double nd = CHAIN_RANGE;
		for (int i = 0; i < coins.Size(); i++)
		{
			let cn = coins[i];
			if (!cn || cn.used || cn.pn != s.pn) continue;
			double d = cur.Distance3D(cn);
			if (d < nd && cur.CheckSight(cn, SF_IGNOREVISIBILITY)) { next = cn; nd = d; }
		}
		if (next)
		{
			RSLD3_Gfx.Line(cur.pos, next.pos, gold, 3, 6, 5, 1.0);
			cur.Pop(gold, white);
			cur = next; cur.used = true; mult *= 2; legs++;
		}
		// the nearest hostile monster the coin can see
		Actor best; double bd = SHOT_RANGE + 1;
		let it = BlockThingsIterator.Create(cur, SHOT_RANGE);
		while (it.Next())
		{
			let a = it.thing;
			if (!RSLD_NewFx.Foe(a)) continue;
			double d = cur.Distance3D(a);
			if (d < bd && cur.CheckSight(a, SF_IGNOREVISIBILITY)) { best = a; bd = d; }
		}
		cur.A_StartSound("world/ricochet" .. random(1, 3), CHAN_AUTO, CHANF_OVERLAP, 1.0);
		if (!best) { s.Log(String.Format("the shot hit a coin (%d leg(s)): no monster in sight of it", legs)); cur.Pop(gold, white); return; }
		Vector3 c = best.pos + (0, 0, best.height * 0.6);
		RSLD3_Gfx.Line(cur.pos, c, gold, 3, 7, 5, 1.0);
		RSLD3_Gfx.Burst(c, gold, 10, 3, 3, 10);
		int dmg = max(1, int(p.damage * mult));
		int hp = best.health;
		let h = RSLD.H();
		if (h) h.inDamage = true;	// the bounce is this pellet's, not a new shot
		best.DamageMobj(cur, mo, dmg, p.damageType, DMG_THRUSTLESS);
		if (h) h.inDamage = false;
		s.Log(String.Format("RICOCHET off %d coin(s) to %s, %.0f units: %d x%.0f = %d (health %d -> %d)", legs, best.GetClassName(), bd, p.damage, mult, dmg, hp, best ? best.health : 0));
		cur.Pop(gold, white);
	}
}

// the coin: its own little flight (no collision: a pellet's line meets it by arithmetic), spinning gold, a quarter gravity
class RSLD3_Coin : Actor
{
	int pn, age, hang, landed;
	PlayerPawn mo;
	bool used;

	Default
	{
		+NOINTERACTION
		+NOBLOCKMAP
		+NOGRAVITY
		+BRIGHT
		Scale 0.35;
	}

	void Pop(TextureID gold, TextureID white)
	{
		RSLD3_Gfx.Burst(pos, gold, 12, 3, 2.5, 10);
		RSLD3_Gfx.P(pos, white, 16, 4, (0, 0, 0), 1.0, -3);
		Destroy();
	}

	override void Tick()
	{
		age++;
		if (age > 140 || (landed && ++landed > 20)) { Destroy(); return; }
		frame = (age >> 1) & 1;	// face, edge, face: it spins
		if (landed) { alpha = 1.0 - landed / 20.0; return; }
		if (hang > 0) { hang--; return; }
		vel.z -= 0.25;
		Vector3 np = pos + vel;
		double fz = GetZAt(np.x, np.y, 0, GZF_ABSOLUTEPOS);
		if (np.z <= fz) { np.z = fz; vel = (0, 0, 0); landed = 1; A_SetRenderStyle(1.0, STYLE_Translucent); }
		SetOrigin(np, true);
	}

	States
	{
	Spawn:
		R3CN A -1 Bright;
		Stop;
	}
}
