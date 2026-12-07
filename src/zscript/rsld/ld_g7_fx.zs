// ld_g7_fx.zs -- G7 (R3b, round 3, 2026-11-06): LegenDoom 3.0's melee effects on BD22 VR's real VR punches and BD22's
// chainsaw. Numbers: numbers_g7.zs (ldl_patch/tools/numbers/g7.rules, each with its LegenDoom file:line).
//
// The fists. A real punch (rsq/fists.zs RSQ_FistHand: a fast, forward blow of the controller) lands BD22's own strike
// (MeleeStrikeNormal, MeleeStrike1Berserked with berserk) from the hand; the foundation hands it to the fist's
// effect (OnMelee) and its damage to ModifyDamage / OnHit. Owner, round 4: "fist legendaries: both fists (the off hand's
// free fist too)": the free off hand (RSQ_Hands) is BD22's fists weapon there (Melee_Attacks: LegenDoom's Fists slot),
// so every effect below works on either fist, each hand with its own trigger and its own state (handler.zs HandWeapon,
// StrikeHand: the hand comes from rsq/fists.zs's record of the punch). Round 4 also: "charge / hold with real arms: the
// fist's trigger held, plus damage scaled by swing speed": RSLD_G7.Swing below (RSQ Melee's rule, built here).
// Owner, round 3 (Q11): NO pushes on the player (Lunging's launch, Facekicking's jump kick velocity, Hunting's recoil
// push): their damage parts are kept. "Charge" and "hold" with real arms, from RSQ Melee's ideas, built HERE (RSQ Melee
// need not be loaded): RSQ Melee's Star Punch reads "a punch thrown with that hand's trigger squeezed" (gloves.zs
// STAR PUNCH); BD22 VR's own No Trigger Punch leaves the fists' trigger free in VR. So the fist hand's TRIGGER HELD is
// LegenDoom's "fire held": OnePunch charges while it is held and the next real punch thrown with it still held is the
// One Punch; Blaster fires its plasma balls while it is held. Round 4: the swing-speed damage is taken too (Swing);
// RSQ Melee's punch kinds (jab / hook / uppercut) are not.
// The chainsaw: its A_Saw / A_CustomPunch hitscans come as pellets of a melee pull (s.melee, slot 1).
// Silent effects (owner: voice / scream effects mechanics only): Imaginary, NorthernStar.

class RSLD_G7Effect : RSLD_Effect
{
	int hold[MAXPLAYERS * 2];		// tics the fist's trigger has been down (index pn * 2 + hand)
	int tic1[MAXPLAYERS * 2], tic2[MAXPLAYERS * 2];
	bool f1[MAXPLAYERS * 2], f2[MAXPLAYERS * 2];

	static int K(int pn, int hand) { return clamp(pn * 2 + hand, 0, MAXPLAYERS * 2 - 1); }
	static bool Fist(RSLD_Shot s) { return s && s.melee && s.slot == 0; }
	static bool Saw(RSLD_Shot s) { return s && s.melee && s.slot == 1; }
	static bool Berserk(Actor mo) { return mo && mo.FindInventory("PowerStrength", true) != null; }
	static bool StrikeHit(RSLD_Hit h) { return h && h.inflictor && RSLD_Handler.IsStrike(h.inflictor); }

	// the fist's reach: BD22 VR's strike flies REACH a tic for its life (fists.zs); LegenDoom's ratio of ranges on it
	static void Reach(Actor strike, double ratio)
	{
		if (strike && ratio > 0) strike.vel *= ratio;
	}

	// a test punch for the rig probe (no controller swing on the rig): BD22's own strike from the main hand along the
	// aim, the way fists.zs throws a real one
	static Actor ProbePunch(PlayerPawn mo)
	{
		if (!mo) return null;
		Name sn = Berserk(mo) ? 'MeleeStrike1Berserked' : 'MeleeStrikeNormal';
		class<Actor> sc = RSLD.AC(sn);
		if (!sc) return null;
		Vector3 at = RSVR_VRHand.InVR(mo) ? RSVR_VRHand.HandPos(mo) : mo.pos + (0, 0, mo.Height * 0.6);
		let a = Actor.Spawn(sc, at, ALLOW_REPLACE);
		if (!a) return null;
		a.target = mo;
		a.angle = mo.angle;
		a.pitch = mo.pitch;
		a.Vel3DFromAngle(16, a.angle, a.pitch);
		mo.A_StartSound("Melee/Swing", CHAN_AUTO, CHANF_OVERLAP);
		RSLD.Log(String.Format("G7 probe: a test punch (%s) from the main hand", sn));
		return a;
	}

	override void OnProbe(RSLD_Shot s)
	{
		if (s && s.mo && s.slot == 0) ProbePunch(s.mo);
	}

	// the fist's trigger, every tic a fist is in that hand (main: BD22's fists weapon; off: the free fist)
	void Trigger(RSLD_Held c)
	{
		if (c.slot != 0) return;
		int k = K(c.pn, c.hand);
		if (RSLD_G5.Pressed(c.mo, c.hand)) hold[k]++;
		else hold[k] = 0;
	}
}

// the chainsaw's "doesn't move the player" (RazorEdge; Extended's and Imaginary's SF_NOPULLIN | SF_NOTURN): token read
// by our Saw.dec's A_Saw / A_CustomPunch flags; renewed every tic the saw is held (it runs out by itself: RSLD_G5Token)
class RSLD_G7NoTurn : RSLD_G5Token {}

class RSLD_G7 play
{
	// owner, round 4: "charge / hold with real arms: the fist's trigger held, plus damage scaled by swing speed". RSQ
	// Melee's rule, built here (RSQ Melee need not be loaded): power = (speed - 2 m/s) / (7 - 2 m/s), 0..1, and the punch
	// does x(1 + power): x1 at 2 m/s or slower, x2 at 7 m/s or faster (RSQ_UBQSeries/Melee zscript/rsqml/gloves.zs:1105-1115
	// rsqml_punch_min_speed 2.0 / rsqml_punch_full_speed 7.0, :1159 damage x (1 + lastPower)). On top of LegenDoom's number
	// for the effect (a set number too: Facekicking's kick). Only a punch thrown with an arm (rsq/fists.zs records its
	// speed); BD22's canned trigger punch and the rig's test punch without a speed land as LegenDoom's number.
	const SWING_MIN = 2.0;
	const SWING_FULL = 7.0;
	static void Swing(RSLD_Shot s, RSLD_Hit h)
	{
		if (!s || !h || !s.melee || s.slot != 0 || !h.inflictor || !RSLD_Handler.IsStrike(h.inflictor)) return;
		int hand;
		double mps;
		[hand, mps] = RSQ_Fists.Lookup(h.inflictor);
		if (hand < 0) return;
		double m = 1.0 + clamp((mps - SWING_MIN) / (SWING_FULL - SWING_MIN), 0.0, 1.0);
		if (h.setDamage >= 0) h.setDamage = int(h.setDamage * m + 0.5);
		else h.mult *= m;
		// built only when it prints (performance, 2026-11-27: every punch hit)
		if (RSLD.Debug()) s.Log(String.Format("swing %.1f m/s (%s fist): x%.2f (RSQ Melee's 2 -> 7 m/s rule)", mps, RSLD.HandName(hand), m));
	}

	// a test punch for the rig probe (netevent rsld_punch:<hand> <speed x 100>): BD22's own strike from that hand along
	// its aim, recorded with that swing speed as rsq/fists.zs records a real one
	static Actor TestPunch(PlayerPawn mo, int hand, double mps)
	{
		if (!mo) return null;
		Name sn = mo.FindInventory("PowerStrength", true) ? 'MeleeStrike1Berserked' : 'MeleeStrikeNormal';
		class<Actor> sc = RSLD.AC(sn);
		if (!sc) return null;
		bool vr = RSVR_VRHand.InVR(mo);
		Vector3 at = vr ? (hand == RSLD.OFF ? RSVR_VRHand.OffPos(mo) : RSVR_VRHand.HandPos(mo)) : mo.pos + (0, 0, mo.Height * 0.6);
		double a = mo.angle, p = mo.pitch;
		if (mo.OverrideAttackPosDir)
		{
			Vector3 d = hand == RSLD.OFF ? mo.OffhandDir(mo, a, p) : mo.AttackDir(mo, a, p);
			a = d.x; p = d.y;
		}
		let s = Actor.Spawn(sc, at, ALLOW_REPLACE);
		if (!s) return null;
		s.target = mo;
		s.angle = a;
		s.pitch = p;
		s.Vel3DFromAngle(RSQ_FistHand.REACH, a, p);
		RSQ_Fists.Record(s, hand, mps);
		mo.A_StartSound("Melee/Swing", CHAN_AUTO, CHANF_OVERLAP);
		RSLD.Log(String.Format("G7 probe: a test punch (%s) from the %s hand at %.1f m/s", sn, RSLD.HandName(hand), mps));
		return s;
	}

	// 2.0.4b (owner 2026-11-07: "Extended and Imaginary = LONGER BLADE REACH"): BD22 VR's chainsaw cuts by bar contact
	// (rsvr/melee.zs), so LegenDoom's longer saw range is a longer reach of the cut: renewed every tic the saw is held
	// (mul: x the saw's own reach, hand to bar tip; point: what the bar points at, up to that many units from the hand)
	static void SawReach(RSLD_Held c, double mul, double point)
	{
		if (!c || c.slot != 1 || !c.mo) return;
		let h = RSVR_MeleeHandler.HandOf(c.mo, c.hand == RSLD.OFF);
		if (!h) return;
		h.ldSawMul = mul;
		h.ldSawPoint = point;
		h.ldSawTic = level.maptime;
	}
	// the cut's distance from the hand and the saw's own reach, for the proof line
	static void SawCutLog(RSLD_Shot s, string what)
	{
		let h = RSVR_MeleeHandler.HandOf(s.mo, s.hand == RSLD.OFF);
		if (h) s.Log(String.Format("%s: the cut landed %.0f from the hand (the bar's own reach %.0f)", what, h.ldSawCut, h.ldSawBar));
	}

	static void NoTurn(RSLD_Held c)
	{
		if (!c || c.slot != 1 || !c.mo) return;
		let it = RSLD_G5Token(c.mo.FindInventory("RSLD_G7NoTurn"));
		if (!it) { c.mo.GiveInventory("RSLD_G7NoTurn", 1); it = RSLD_G5Token(c.mo.FindInventory("RSLD_G7NoTurn")); }
		if (it) { it.Amount = 1; it.refreshed = level.maptime; }
	}

	// BD22's own strike damage of a class (brutal22test6 Melee.dec: MeleeStrikeNormal 10, MeleeStrike1Berserked 60),
	// read from the class itself at run time (a dummy that never ticks)
	static int StrikeDamage(string cls)
	{
		class<Actor> c = RSLD.AC(cls);
		if (!c) return 0;
		let a = Actor.Spawn(c, (0, 0, 0), NO_REPLACE);
		if (!a) return 0;
		int d = a.GetMissileDamage(0, 1);
		a.Destroy();
		return d;
	}
}

// ---- ColdBlooded (C: Fi), "Damage starts off at Berserk levels, Berserk reduces it": LegenDoom's FireColdBlooded punches
// 20 x random(1,10) without berserk (its berserk level) and 2 x with it (its normal level). Ours (scope "R"): BD22's own
// two fist strikes: without berserk the punch does what BD22's berserk punch does (x60/10), with berserk what its
// normal punch does (x10/60).
class RSLD_Fx_ColdBlooded : RSLD_G7Effect
{
	int dn, db;

	override void ModifyDamage(RSLD_Shot s, RSLD_Hit h)
	{
		if (!Fist(s) || !StrikeHit(h)) return;
		if (dn <= 0) { dn = RSLD_G7.StrikeDamage("MeleeStrikeNormal"); db = RSLD_G7.StrikeDamage("MeleeStrike1Berserked"); }
		if (dn <= 0 || db <= 0) return;
		bool b = Berserk(s.mo);
		h.mult *= b ? double(dn) / db : double(db) / dn;
		// built only when it prints (performance, 2026-11-27: every punch hit)
		if (RSLD.Debug()) s.Log(String.Format("cold-blooded: %s: BD22's %s punch level (x%.2f)", b ? "berserk lowers it" : "no berserk", b ? "normal" : "berserk", b ? double(dn) / db : double(db) / dn));
	}
}

// ---- Extended (R: Fi Cs), "Has longer range": LegenDoom's fist reaches 256 where it reaches 64 (x4), its chainsaw 256
// where 65, both without turning or pulling the player. Ours: the strike reaches 4x as far; the saw's hitscan range
// x256/65 and our saw never turns or pulls you while it carries Extended (Saw.dec reads RSLD_G7NoTurn).
// 2.0.4b (owner 2026-11-07): in VR the saw cuts by bar contact (rsvr/melee.zs): its cut reaches x256/65 of the saw's own
// reach (the hand to the bar's tip), along the bar (RSLD_G7.SawReach).
class RSLD_Fx_Extended : RSLD_G7Effect
{
	// lane L2 2026-12-07: a flame gun of the Chainsaw slot throws its flames farther (l2_flame.zs)
	override void OnMissile(RSLD_Shot s, Actor m) { if (RSLD_L2Flame.Flame(s)) RSLD_L2Flame.Farther(s, m, Num("cs_range") / max(1, RSLD.Num("Base", "cs_range"))); }

	override void WhileHeld(RSLD_Held c)
	{
		RSLD_G7.NoTurn(c);
		RSLD_G7.SawReach(c, Num("cs_range") / max(1, RSLD.Num("Base", "cs_range")), 0);
	}

	override void OnMelee(RSLD_Shot s, Actor strike)
	{
		if (Saw(s)) { RSLD_G7.SawCutLog(s, String.Format("extended: VR saw reach x%.2f", Num("cs_range") / max(1, RSLD.Num("Base", "cs_range")))); return; }
		if (!Fist(s)) return;
		double r = Num("fi_range") / max(1, RSLD.Num("Base", "fi_range"));
		Reach(strike, r);
		s.Log(String.Format("extended: the punch reaches x%.2f", r));
	}

	override bool OnPellet(RSLD_Shot s, RSLD_Pellet p)
	{
		if (!Saw(s)) return false;
		double r = Num("cs_range") / max(1, RSLD.Num("Base", "cs_range"));
		p.range *= r;
		if (p.index == 0) s.Log(String.Format("extended: saw range %.0f (x%.2f), no turn / pull", p.range, r));
		return false;
	}
}

// ---- RazorEdge (C: Fi Cs), "Doesn't move the player when attacking enemies": LegenDoom's CPF_NOTURN / SF_NOPULLIN |
// SF_NOTURN. Ours: the VR fists never turn or pull the player already (fists.zs); the chainsaw stops turning and pulling
// you while it carries RazorEdge (Saw.dec reads RSLD_G7NoTurn).
class RSLD_Fx_RazorEdge : RSLD_G7Effect
{
	override void WhileHeld(RSLD_Held c) { RSLD_G7.NoTurn(c); }
	override bool OnPellet(RSLD_Shot s, RSLD_Pellet p)
	{
		if (Saw(s) && p.index == 0) s.Log("razor edge: the saw neither turns nor pulls you (SF_NOTURN | SF_NOPULLIN)");
		return false;
	}
	override void OnMelee(RSLD_Shot s, Actor strike)
	{
		if (Fist(s)) s.Log("razor edge: the VR punch never turns or moves you (as LegenDoom's CPF_NOTURN)");
		// 2.0.4b: the VR saw's cut (rsvr/melee.zs) is a missile into the body: it never turns or pulls you
		// built only when it prints (performance, 2026-11-27: every saw cut)
		if (Saw(s) && s.mo && RSLD.Debug()) s.Log(String.Format("razor edge: the VR saw cut neither turns nor pulls you (player at %.0f %.0f angle %.1f)", s.mo.pos.x, s.mo.pos.y, s.mo.angle));
	}
}

// ---- Lunging (U: Fi), "Launches you fist extended in the direction you are looking": owner round 3: NO launch. Its
// damage part: the lunge's punch 4 x random(1,10) where the fist does 2 x (x2), reaching 96 where 64 (x1.5).
class RSLD_Fx_Lunging : RSLD_G7Effect
{
	override void OnMelee(RSLD_Shot s, Actor strike)
	{
		if (!Fist(s)) return;
		Reach(strike, Num("range") / max(1, RSLD.Num("Base", "fi_range")));
		s.Log(String.Format("lunging (no launch: owner): punch x%.1f, reach x%.2f", Num("dmg") / max(1, RSLD.Num("Base", "fi_dmg")), Num("range") / max(1, RSLD.Num("Base", "fi_range"))));
	}
	override void ModifyDamage(RSLD_Shot s, RSLD_Hit h)
	{
		if (Fist(s) && StrikeHit(h)) h.mult *= Num("dmg") / max(1, RSLD.Num("Base", "fi_dmg"));
	}
}

// ---- Facekicking (E: Fi), "Kicks enemies, can do jump kicks in midair": LegenDoom's kick does 20 (berserk 200) at 120
// and leaves its LDFacekickingReflector 32 ahead (bounces shots back); in the air, if its LDFacekickingCooldown (40 tics)
// is not running, the jump kick does 40 (400) at 100 and starts the cooldown. Owner round 3: NO jump-kick launch.
// Ours: every real punch is that kick (LegenDoom's damage, E), reaching LegenDoom's ratio of its range; off the ground
// it is the jump kick. The reflector is LegenDoom's own actor; its pain sound (LegenDoom's fists/hitwall) is off.
class RSLD_Fx_Facekicking : RSLD_G7Effect
{
	override void OnMelee(RSLD_Shot s, Actor strike)
	{
		if (!Fist(s) || !s.mo || !strike) return;
		bool air = s.mo.pos.z > s.mo.floorz + 1 && !s.mo.bONMOBJ;
		bool cool = RSLD.Has(s.mo, "LDFacekickingCooldown") > 0;
		bool b = Berserk(s.mo);
		bool jump = air && !cool;
		s.i1 = int(jump ? Num(b ? "jump_bers" : "jump") : Num(b ? "kick_bers" : "kick"));
		Reach(strike, Num(jump ? "jump_range" : "kick_range") / max(1, RSLD.Num("Base", "fi_range")));
		if (jump) RSLD.Give(s.mo, "LDFacekickingCooldown");
		class<Actor> rc = RSLD.AC("LDFacekickingReflector");
		if (rc)
		{
			Vector3 dir = strike.vel.Length() > 0 ? strike.vel.Unit() : (cos(s.mo.angle), sin(s.mo.angle), 0);
			let r = Actor.Spawn(rc, strike.pos + dir * Num("ahead"), NO_REPLACE);
			if (r) { r.PainChance = 0; r.target = s.mo; }
		}
		s.Log(String.Format("facekicking: %s, %d damage (LegenDoom's), reflector ahead", jump ? "jump kick (cooldown on)" : "kick", s.i1));
	}
	override void ModifyDamage(RSLD_Shot s, RSLD_Hit h)
	{
		if (!Fist(s) || !StrikeHit(h) || s.i1 <= 0) return;
		// lane L2 2026-12-07: the axe / Dragonslayer blade (a Fists-slot gun, handler.zs IsStrike) is far stronger than a
		// punch: LegenDoom's kick in place of its damage cut it to 20 (rig re2: the sword's 600 a hit -> 60). On a blade
		// the kick is LegenDoom's ratio instead: kick over its punch's mean (2 x random(1,10) = 11, Fist.dec:225)
		if (RSLD_L2.Blade(h.inflictor)) { h.mult *= s.i1 / (RSLD.Num("Base", "fi_dmg") * 5.5); return; }
		h.setDamage = s.i1;
	}
}

// ---- OnePunch (E: Fi), "Attack has a huge cooldown, unleashes a line of destruction": LegenDoom: fire held 4 tics
// charges; let go: a punch of 10000 at 96 and its LDOnePunchProjectile (speed 80, ripping 50 x random(1,8), every tic
// an explosion of 32 x its scale over 200 while its scale grows 0.04 from 0.6; on impact x1.5 and over 256), then
// LDOnePunchCooldown (60 s); in the cooldown it punches normally. Ours (RSQ Melee's Star Punch seam: the hand's trigger
// squeezed through a real punch): hold the fist's trigger 4 tics to charge (Plasma/Charge), then throw a real punch
// with it still held: that punch is the One Punch (10000) and the line flies from the fist along the blow. The line is
// built here with LegenDoom's numbers and LegenDoom's own visuals (shockwave, ground smoke); its sounds are ours (scope
// 4: Kick/Swing, BFG/Explosion), never LegenDoom's. LegenDoom's own cooldown powerup is given.
class RSLD_G7OnePunchLine : FastProjectile
{
	double grow, rad, dist, dscale, ddist, high;
	Default
	{
		Radius 6; Height 4; Speed 80; Damage 50;
		Projectile;
		+THRUSPECIES +RIPPER +BLOODLESSIMPACT +FORCERADIUSDMG +FORCEPAIN
		Species "Player";
		RenderStyle "None";
	}
	States
	{
	Spawn:
		TNT1 A 1 Fly();
		Loop;
	Death:
		TNT1 A 1 Boom();
		Stop;
	}
	void Visual(string cls, double vx, double ang)
	{
		class<Actor> c = RSLD.AC(cls);
		if (!c) return;
		let v = Spawn(c, pos, NO_REPLACE);
		if (!v) return;
		v.target = target;
		v.Scale = Scale;
		v.angle = angle + ang;
		v.VelFromAngle(vx, v.angle);
	}
	void Fly()
	{
		Visual("LDOnePunchShockwave", 0, 0);
		if (pos.z <= floorz + high) { Visual("LDOnePunchGroundSmoke", -10, 90); Visual("LDOnePunchGroundSmoke", -10, -90); }
		A_Explode(int(rad * Scale.X), int(dist), 0);
		Scale += (grow, grow);
	}
	void Boom()
	{
		Scale *= dscale;
		A_Explode(int(rad * Scale.X), int(ddist), 0);
		A_StartSound("BFG/Explosion", CHAN_AUTO);
		Visual("LDOnePunchShockwave", 0, 0);
		for (int a = 0; a < 360; a += 15) Visual("LDOnePunchGroundSmoke", 20, a);
	}
}

class RSLD_Fx_OnePunch : RSLD_G7Effect
{
	override void WhileHeld(RSLD_Held c)
	{
		Trigger(c);
		if (c.slot != 0) return;
		int k = K(c.pn, c.hand);
		bool cool = RSLD.Has(c.mo, "LDOnePunchCooldown") > 0;
		bool charged = !cool && hold[k] >= Num("charge");
		if (charged && !f1[k]) { c.mo.A_StartSound("Plasma/Charge", CHAN_AUTO, CHANF_OVERLAP); RSLD.Log(String.Format("OnePunch: %s fist charged (%d tics held): throw a punch with the trigger held", RSLD.HandName(c.hand), hold[k])); }
		f1[k] = charged;
	}

	override void OnProbe(RSLD_Shot s) {}	// the rig throws its test punch with netevent rsld_punch (handler.zs)

	override void OnMelee(RSLD_Shot s, Actor strike)
	{
		if (!Fist(s) || !strike) return;
		int k = K(s.pn, s.hand);
		if (!f1[k] || !RSLD_G5.Pressed(s.mo, s.hand))
		{
			if (RSLD.Has(s.mo, "LDOnePunchCooldown") > 0) s.Log("one punch: cooling down (LegenDoom's LDOnePunchCooldown): a normal punch");
			return;
		}
		s.b1 = true;
		f1[k] = false;
		hold[k] = 0;
		Reach(strike, Num("range") / max(1, RSLD.Num("Base", "fi_range")));
		let l = RSLD_G7OnePunchLine(Actor.Spawn("RSLD_G7OnePunchLine", strike.pos, NO_REPLACE));
		if (l)
		{
			l.target = s.mo;
			l.angle = strike.angle;
			l.pitch = strike.pitch;
			l.SetDamage(int(Num("p_dmg")));
			l.Scale = (Num("p_scale"), Num("p_scale"));
			l.grow = Num("p_grow"); l.rad = Num("p_rad"); l.dist = Num("p_dist");
			l.dscale = Num("p_dscale"); l.ddist = Num("p_ddist"); l.high = Num("p_high");
			l.Vel3DFromAngle(Num("p_speed"), l.angle, l.pitch);
			s.TagMissile(l);
		}
		RSLD.Give(s.mo, "LDOnePunchCooldownGiver");
		s.mo.A_StartSound("Kick/Swing", CHAN_AUTO, CHANF_OVERLAP);
		s.Log(String.Format("ONE PUNCH: %d at reach x%.1f, the line of destruction flies, cooldown %d s", int(Num("dmg")), Num("range") / max(1, RSLD.Num("Base", "fi_range")), int(abs(Num("cooldown")))));
	}

	override void ModifyDamage(RSLD_Shot s, RSLD_Hit h)
	{
		if (s.b1 && StrikeHit(h)) h.setDamage = int(Num("dmg"));
	}
}

// ---- Blaster (R: Fi), "Holding fire will cause you to fire plasma balls slowly": LegenDoom: after its punch (4 tics),
// 6 and 6 more, a plasma ball every 14 tics while fire is held (LDBlasterProjectile: 30, speed 35; berserk
// LDBlasterBerserkProjectile 90, speed 30). Ours: the main fist's trigger held (BD22 VR's No Trigger Punch leaves it
// free) fires BD22's own plasma ball (Plasma_Ball: our look, our impact sound; Plasma/Fire) from the fist where the
// controller points, at LegenDoom's damage (exact) and speed, first one 16 tics after the press, then every 14.
class RSLD_Fx_Blaster : RSLD_G7Effect
{
	Array<Actor> balls;
	Array<int> ballDmg;

	override void WhileHeld(RSLD_Held c)
	{
		Trigger(c);
		if (c.slot != 0) return;
		int k = K(c.pn, c.hand);
		int lead = int(Num("lead1") + Num("lead2") + Num("lead3"));
		int every = int(Num("loop") - Num("loop_rf"));
		if (hold[k] < lead || every <= 0 || (hold[k] - lead) % every != 0) return;
		class<Actor> bc = RSLD.AC("Plasma_Ball");
		if (!bc) return;
		bool b = Berserk(c.mo);
		Vector3 at;
		double a, pt;
		[at, a, pt] = RSLD_G2.Muzzle(c.mo, c.hand, c.mo.angle, c.mo.pitch);
		a += frandom[rsld_g7](-0.25, 0.25);
		let m = Actor.Spawn(bc, at, ALLOW_REPLACE);
		if (!m) return;
		m.target = c.mo;
		m.angle = a;
		m.pitch = pt;
		m.Vel3DFromAngle(Num(b ? "speed_bers" : "speed"), a, pt);
		balls.Push(m);
		ballDmg.Push(int(Num(b ? "dmg_bers" : "dmg")));
		if (balls.Size() > 32) { balls.Delete(0); ballDmg.Delete(0); }
		c.mo.A_StartSound("Plasma/Fire", CHAN_AUTO, CHANF_OVERLAP);
		RSLD.Log(String.Format("Blaster: plasma ball from the %s fist (%d damage, speed %.0f), trigger held %d tics", RSLD.HandName(c.hand), ballDmg[ballDmg.Size() - 1], Num(b ? "speed_bers" : "speed"), hold[k]));
	}

	override void OnMissile(RSLD_Shot s, Actor m)
	{
		int i = balls.Find(m);
		if (i < balls.Size()) { s.i1 = ballDmg[i]; s.Log(String.Format("blaster ball: %d damage on what it hits", s.i1)); }
	}

	override void ModifyDamage(RSLD_Shot s, RSLD_Hit h)
	{
		if (s.i1 > 0 && h.inflictor && balls.Find(h.inflictor) < balls.Size()) h.setDamage = s.i1;
	}
}

// ---- NorthernStar (E: Fi; SILENT: owner, the Kenshiro voice is not carried), "Rapid punching that stuns and delays
// damage": LegenDoom's punches do 0 on the hit; each one (re)starts LDNorthernStarStunActive (60 tics) on the enemy,
// which is kept in pain (a 0-damage FORCEPAIN hit every tic) for as long as it lasts, and leaves one
// LDNorthernStarDamager (35, exact) that lands when the stun runs out: the more punches, the more lands at once.
// Ours: every real punch that lands is such a hit (LegenDoom's own stun item and damager, E); the stun-lock is ours
// (TriggerPainChance every tic, no sound). Owner, round 4: "NorthernStar: include the closing blow, monsters only (never
// pushes the player)": LegenDoom's combo ends with LDNorthernStarFistsFinalPuff's A_RadiusThrust(20000, 20,
// RTF_NOIMPACTDAMAGE, 20) where the last punch lands. Real punches have no "combo end", so it comes when the stun runs out
// (the damagers land then too): from the target's near side, the engine's radius thrust rule (P_RadiusAttack: full force
// within 20 of a thing's edge, thrust force x 0.5 / mass, away from the spot, no Z) on MONSTERS only: never a player.
class RSLD_G7Stun : Thinker
{
	Actor t;
	PlayerPawn mo;
	RSLD_Shot s;
	override void Tick()
	{
		if (!t) { Destroy(); return; }
		if (RSLD.Has(t, "LDNorthernStarStunActive") <= 0) { Blow(); Destroy(); return; }
		if (t.health > 0) t.TriggerPainChance('Melee', true);
	}
	void Blow()
	{
		double force = RSLD.Num("NorthernStar", "thrust"), dist = RSLD.Num("NorthernStar", "trad"), full = RSLD.Num("NorthernStar", "tfull");
		Vector3 spot = t.pos + (0, 0, t.Height * 0.5);
		if (mo && (mo.pos.xy - t.pos.xy).Length() > 0.01) spot.xy = t.pos.xy + (mo.pos.xy - t.pos.xy).Unit() * t.radius;	// the punch lands on the near side
		int n = 0;
		string got = "";
		let it = BlockThingsIterator.CreateFromPos(spot.x, spot.y, spot.z, t.Height, dist + 128, false);
		while (it.Next())
		{
			let a = it.thing;
			if (!a || a.player || !a.bISMONSTER || a.bDONTTHRUST || a.Mass <= 0) continue;	// monsters only (owner: never the player)
			double dd = max(0.0, (a.pos.xy - spot.xy).Length() - a.radius);
			if (dd >= dist) continue;
			double pts = dd <= full ? force : force * (dist - dd) / max(1.0, dist - full);
			double th = pts * 0.5 / a.Mass;
			double ang = (a.pos.xy - spot.xy).Length() > 0.01 ? VectorAngle(a.pos.x - spot.x, a.pos.y - spot.y) : (mo ? mo.AngleTo(a) : a.angle + 180);
			a.Thrust(th, ang);
			n++;
			got = got .. String.Format(" %s +%.0f", a.GetClassName(), th);
		}
		string msg = String.Format("northern star: the closing blow (LegenDoom's A_RadiusThrust %d over %d): %d monster%s thrown:%s", int(force), int(dist), n, n == 1 ? "" : "s", got);
		if (s) s.Log(msg); else RSLD.Log(msg);
	}
}

class RSLD_Fx_NorthernStar : RSLD_G7Effect
{
	override void ModifyDamage(RSLD_Shot s, RSLD_Hit h)
	{
		let t = h.target;
		if (!Fist(s) || !StrikeHit(h) || !t || !t.bISMONSTER || t.health <= 0) return;
		h.setDamage = 0;
		class<Inventory> st = RSLD.IC("LDNorthernStarStunActive");
		class<Actor> dc = RSLD.AC("LDNorthernStarDamager");
		if (!st || !dc) return;
		t.TakeInventory(st, 1);
		t.GiveInventory(st, 1);
		let d = Actor.Spawn(dc, t.pos, NO_REPLACE);
		if (d) { d.target = s.mo; d.tracer = t; }
		bool running = false;
		let it = ThinkerIterator.Create("RSLD_G7Stun", Thinker.STAT_DEFAULT);
		RSLD_G7Stun k;
		while ((k = RSLD_G7Stun(it.Next()))) if (k.t == t) { running = true; break; }
		if (!running) { let n = new("RSLD_G7Stun"); n.t = t; n.mo = s.mo; n.s = s; }
		s.Log(String.Format("northern star: %s stunned %d tics, %d more damage waits for the stun's end (LegenDoom's damager)",
			t.GetClassName(), int(Num("stun")), int(Num("dmg"))));
	}
}

// ---- Lacerating (E: Cs), "Does more damage the longer you saw enemies": LegenDoom's saw does x(count + 4) / 4, count
// (LDLaceratingCounter, max 40) going up by one on each hit that comes within 10 tics of the last (LDLaceratingTimer),
// back to 1 otherwise. Ours: the same count on our saw's hits, its multiplier on our saw's damage.
class RSLD_Fx_Lacerating : RSLD_G7Effect
{
	int count[MAXPLAYERS], last[MAXPLAYERS];

	// lane L2 2026-12-07: the flame guns of the Chainsaw slot ramp the same way on what they keep burning (l2_flame.zs)
	static bool Cuts(RSLD_Shot s, RSLD_Hit h) { return (Saw(s) && h.target && h.target.bISMONSTER) || RSLD_L2Flame.FlameHit(s, h); }

	override void ModifyDamage(RSLD_Shot s, RSLD_Hit h)
	{
		if (!Cuts(s, h)) return;
		double div = max(1, Num("div"));
		h.mult *= (count[s.pn] + Num("add")) / div;
	}

	override void OnHit(RSLD_Shot s, RSLD_Hit h)
	{
		if (!Cuts(s, h)) return;
		int pn = s.pn;
		if (level.maptime - last[pn] <= Num("timer")) count[pn] = min(count[pn] + 1, int(Num("max")));
		else count[pn] = 1;
		last[pn] = level.maptime;
		// the numbers read as before (same calls, same order); the string built only when it prints (performance,
		// 2026-11-27: every saw hit)
		double add = Num("add"), div = max(1, Num("div"));
		if (RSLD.Debug()) s.Log(String.Format("lacerating: count %d, next hit x%.2f", count[pn], (count[pn] + add) / div));
	}
}

// ---- Imaginary (E: Cs; SILENT: owner, LegenDoom's "EEEE" voice is not carried), "Uses the power of your mind":
// LegenDoom's saw reaches 512 (where 65), never turns or pulls you, and throws its "EEEE" letters
// (LDImaginaryEEEEAttackSpawner: LegenDoom's own visual, no damage) with each attack. Ours: the same on our saw.
// 2.0.4b (owner 2026-11-07): in VR the saw cuts by bar contact (rsvr/melee.zs): it also cuts whatever the bar points at,
// up to LegenDoom's 512 units from the hand (RSLD_G7.SawReach).
class RSLD_Fx_Imaginary : RSLD_G7Effect
{
	// lane L2 2026-12-07: a flame gun of the Chainsaw slot starts its flames at what it points at (l2_flame.zs)
	override void OnMissile(RSLD_Shot s, Actor m) { if (RSLD_L2Flame.Flame(s)) RSLD_L2Flame.Mind(s, m, Num("range")); }

	override void WhileHeld(RSLD_Held c)
	{
		RSLD_G7.NoTurn(c);
		RSLD_G7.SawReach(c, 0, Num("range"));
	}

	override void OnMelee(RSLD_Shot s, Actor strike)
	{
		if (Saw(s)) RSLD_G7.SawCutLog(s, String.Format("imaginary (silent): VR saw, what the bar points at up to %.0f", Num("range")));
	}

	override void OnPull(RSLD_Shot s)
	{
		if (!Saw(s) || !s.mo) return;
		class<Actor> c = RSLD.AC("LDImaginaryEEEEAttackSpawner");
		if (!c) return;
		Vector3 at;
		double a, pt;
		[at, a, pt] = RSLD_G2.Muzzle(s.mo, s.hand, s.mo.angle, s.mo.pitch);
		let v = Actor.Spawn(c, at, NO_REPLACE);
		if (v) { v.angle = a; v.target = s.mo; }
	}

	override bool OnPellet(RSLD_Shot s, RSLD_Pellet p)
	{
		if (!Saw(s)) return false;
		double r = Num("range") / max(1, RSLD.Num("Base", "cs_range"));
		p.range *= r;
		if (p.index == 0) s.Log(String.Format("imaginary (silent): saw range %.0f (x%.2f), no turn / pull, LegenDoom's EEEE", p.range, r));
		return false;
	}
}
