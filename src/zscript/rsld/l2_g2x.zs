// Lane L2 (2026-12-07): LegenDoom's "bullet" effects on the guns that fire no bullets.
//
// LegenDoom rolls Blastwave, Cursed, Explosive, Heavy, ShortRange, TripleThreat and TwinShot on its rocket launcher,
// plasma rifle and BFG (and Blastwave, Explosive, Heavy, TripleThreat, TwinShot on its fists and chainsaw: the roll
// table, tables.zs Rolls). BD22 VR carried them on the bullet guns only (ld_g2_fx.zs: OnPellet / OnPelletEnd, which a
// rocket, a plasma ball, a BFG ball, a VR punch or a VR saw cut never raise), so on those guns they did nothing (rig
// sweep 2026-12-07: Blastwave / Explosive / TwinShot / TripleThreat on Rocket_Launcher, Melee_Attacks, Chain_Saw: no
// effect, damage as the plain gun). Here each one does on those guns what LegenDoom's own fire state does there:
//   projectiles (our rocket / grenade / plasma ball / BFG ball keep their class, model, sounds; RSLD_Rider, g3_core.zs):
//     TwinShot      a second projectile at frandom(-1,1) deg      RocketLauncher.dec / PlasmaRifle.dec / BFG9000.dec FireTwinShot
//     TripleThreat  two more at +15 and -15 deg                   ... FireTripleThreat
//     ShortRange    three on one line, bursting at LegenDoom's    ... FireShortRange (LDShortRange*: ReactionTime 5,
//                   reach (its ReactionTime x its Speed)            A_Countdown every tic)
//     Cursed        x4 direct hit (rockets x4 blast too); a      EpicSpecialEffects.dec LDCursedRocket / PlasmaBall /
//                   projectile that hits no monster hurts you       BFGBall (Damage x4, A_CheckFlag ISMONSTER on the tracer)
//     Explosive     small blasts where it bursts (rocket / BFG: 4 RareSpecialEffects.dec LDExplosiveRocket (4 x
//                   at 32 around; plasma: 1)                        LDSilentExplosiveBulletPuff at 32), LDExplosivePlasmaBall
//     Heavy         its knockback 4000                            UncommonSpecialEffects.dec LDHeavyRocket / PlasmaBall /
//                                                                   BFGBall ProjectileKickBack 4000
//     Blastwave     LegenDoom's blast in front of the muzzle      CommonSpecialEffects.dec LDBlastwaveRocketLauncher
//                                                                   (160/128), PlasmaRifle (40/96), BFG9000 (800/192)
//   melee (a VR punch / saw cut: the strike BD22 VR spawns where the fist or bar lands, handler.zs IsStrike):
//     TwinShot      the strike lands twice                        Fist.dec:1480 FireTwinShot (two A_CustomPunch),
//                                                                   Chainsaw.dec:1401 (two A_Saw a frame)
//     TripleThreat  two more hits at +-15 deg, LegenDoom's reach  Fist.dec:1467 / Chainsaw.dec:1384 (A_FireBullets +-15, 64 / 65)
//     Explosive     the strike explodes where it lands            RareSpecialEffects.dec LDRareExplosiveFistPuff /
//                                                                   LDExplosiveChainsawPuff (: LDExplosiveBulletPuff 15/64)
//     Heavy         knockback 4000 on what it hits               UncommonSpecialEffects.dec:758 LDHeavyFistsPuff
//     Blastwave     LegenDoom's knife / saw blast where it lands  CommonSpecialEffects.dec LDBlastwaveKnife (20/96, berserk
//                                                                   200/96), LDBlastwaveChainsaw (20/96)
// Numbers: numbers_g2.zs (Explosive, Heavy, Cursed self damage) and l2_numbers.zs (the rest), each with its source line.
// The helpers are RSLD_G3Fx riders that are not effects of their own (no RSLD_Fx_ prefix: the registry skips them).

class RSLD_L2G2 play
{
	const M_TWIN = 1;
	const M_TRIPLE = 2;
	const M_SHORT = 3;
	const M_CURSED = 4;
	const M_EXPLOSIVE = 5;
	const M_HEAVY = 6;

	static RSLD_L2Ride Rider(int mode, string eff)
	{
		let g = RSLD_G3.Reg();
		for (int i = 0; i < g.l2ride.Size(); i++) if (g.l2ride[i] && g.l2ride[i].mode == mode) return g.l2ride[i];
		let r = new("RSLD_L2Ride");
		r.mode = mode; r.name = eff; r.h = RSLD.H();
		g.l2ride.Push(r);
		return r;
	}

	// a G2 effect's OnMissile: ride our projectile (a no-op on the bullet guns: they fire no projectile of these kinds)
	static void OnMissile(RSLD_Shot s, Actor m, int mode, string eff)
	{
		int k = RSLD_G3.Kind(m);
		if (k == RSLD_G3.K_NONE || !s) return;
		let fx = Rider(mode, eff);
		let r = RSLD_G3.Ride(s, m, fx);
		if (r) fx.RiderSpawn(r);
	}

	// a G2 effect's ModifyDamage: what our rider on the projectile changes (direct hit, the BFG ball's blast and rays)
	static void Forward(RSLD_Shot s, RSLD_Hit h)
	{
		let r = RSLD_G3.RiderOf(h.inflictor);
		if (r && r.fx is "RSLD_L2Ride") r.fx.ModifyDamage(s, h);
	}

	// LegenDoom's own blastwave numbers per slot (l2_numbers.zs), and its visual class
	static int, double, string BlastNums(RSLD_Shot s)
	{
		switch (s.slot)
		{
		case 0:
			return int(RSLD.Num("Blastwave", RSLD.Has(s.mo, "PowerStrength") > 0 ? "fi_bdmg" : "fi_dmg")), RSLD.Num("Blastwave", "radius"),
				RSLD.Has(s.mo, "PowerStrength") > 0 ? "LDBlastwaveBerserkKnife" : "LDBlastwaveKnife";
		case 1: return int(RSLD.Num("Blastwave", "cs_dmg")), RSLD.Num("Blastwave", "radius"), "LDBlastwaveChainsaw";
		case 6: return int(RSLD.Num("Blastwave", "rl_dmg")), RSLD.Num("Blastwave", "rl_rad"), "LDBlastwaveRocketLauncher";
		case 7: return int(RSLD.Num("Blastwave", "pr_dmg")), RSLD.Num("Blastwave", "pr_rad"), "LDBlastwavePlasmaRifle";
		case 8: return int(RSLD.Num("Blastwave", "bfg_dmg")), RSLD.Num("Blastwave", "bfg_rad"), "LDBlastwaveBFG9000";
		}
		return 0, 0, "";
	}

	// Blastwave: LegenDoom fires its blastwave missile from the muzzle with every shot (Speed 30, gone after 1 tic: it
	// bursts about 30 units out, CommonSpecialEffects.dec:1586-1601); ours bursts there, next tic (ld_g2_fx.zs's own)
	static void Blastwave(RSLD_Shot s, Vector3 at, double ang, double pit, bool ahead)
	{
		int dmg; double rad; string cls;
		[dmg, rad, cls] = BlastNums(s);
		if (dmg <= 0 || !s.mo) return;
		let b = RSLD_G2_Blastwave(Actor.Spawn("RSLD_G2_Blastwave", at));
		if (!b) return;
		double spd = ahead ? RSLD.Num("Blastwave", "speed") * RSLD.Num("Blastwave", "tics") : 0;
		b.target = s.mo;
		b.dmg = dmg;
		b.rad = int(rad);
		b.step = (cos(pit) * cos(ang), cos(pit) * sin(ang), -sin(pit)) * spd;
		b.ldCls = cls;
		s.Log(String.Format("blastwave %d r%.0f (LegenDoom's %s) %s", dmg, rad, cls, ahead ? "ahead of the muzzle, next tic" : "where the strike landed"));
	}

	// a small LegenDoom explosion (RSLD_G2_Boom: never hurts you) with LegenDoom's visual
	static void Boom(RSLD_Shot s, Vector3 at, bool snd)
	{
		let b = RSLD_G2_Boom(Actor.Spawn("RSLD_G2_Boom", at));
		if (!b || !s) return;
		b.target = s.mo;
		b.dmg = int(RSLD.Num("Explosive", "dmg"));
		b.rad = int(RSLD.Num("Explosive", "radius"));
		b.full = int(RSLD.Num("Explosive", "full"));
		if (snd) b.A_StartSound("Explosion", CHAN_AUTO, 0, 0.6);
		RSLD.LDVisual("LDExplosiveBulletPuff", at, "Pahticools", 0, s.mo);
	}

	// a melee hit's knockback, LegenDoom's 4000 against what the strike carries
	static void Thrust(RSLD_Shot s, RSLD_Hit h, double kick)
	{
		let t = h.target;
		if (!t || !s.mo || t.bNOCLIP || t.bDONTTHRUST || t.Mass <= 0 || h.damage <= 0) return;
		int used = (h.inflictor && h.inflictor.ProjectileKickBack) ? h.inflictor.ProjectileKickBack : gameinfo.defKickback;
		double f = G_SkillPropertyFloat(SKILLP_KickbackFactor);
		double was = clamp(h.damage * 0.125 * used * f / t.Mass, 0., 32.);
		double now = clamp(h.damage * 0.125 * kick * f / t.Mass, 0., 32.);
		if (now <= was) return;
		t.Thrust(now - was, s.mo.AngleTo(t));
		if (RSLD.Debug()) s.Log(String.Format("melee hit %s for %d: thrust %.2f -> %.2f (kickback %d -> %g)", t.GetClassName(), h.damage, was, now, used, kick));
	}

	// is this hit a strike's own (not our explosions, rays, second hits)
	static bool StrikeHit(RSLD_Shot s, RSLD_Hit h)
	{
		return s && s.melee && s.pull > 0 && h.target && h.damage > 0 && !RSLD_G2.Ours(h.inflictor) && !(h.inflictor is "RSLD_G2_Blastwave") && !(h.flags & DMG_EXPLOSION);
	}
}

class RSLD_L2Ride : RSLD_G3Fx
{
	int mode;

	override void RiderSpawn(RSLD_Rider r)
	{
		if (!r || !r.m) return;
		switch (mode)
		{
		case RSLD_L2G2.M_CURSED:
			r.dmgMul *= RSLD_G3.N("Cursed", "proj_mult");
			if (r.kind == RSLD_G3.K_ROCKET || r.kind == RSLD_G3.K_GRENADE) r.explDmgMul *= RSLD_G3.N("Cursed", "rk_expl_mult");
			break;
		case RSLD_L2G2.M_HEAVY:
			r.m.ProjectileKickBack = int(RSLD_G3.N("Heavy", "kick"));
			RSLD_G3.Log(r, String.Format("knockback %d (LegenDoom's Heavy projectile)", r.m.ProjectileKickBack));
			break;
		}
	}

	override void RiderStart(RSLD_Rider r)
	{
		if (!r || !r.m || r.child) return;
		double a, p;
		[a, p] = RSLD_G3.Dir(r.m);
		double spd = r.m.vel.Length();
		if (spd < 1) spd = r.m.Speed;
		switch (mode)
		{
		case RSLD_L2G2.M_TWIN:
		{
			double sp = RSLD_G3.N("TwinShot", "proj_spread");
			RSLD_G3.Child(r, r.m.pos, a + frandom[rsld_l2](-sp, sp), p, spd, 1.0, 1.0, self);
			RSLD_G3.Log(r, String.Format("twin shot: a second %s at +-%g deg", r.m.GetClassName(), sp));
			break;
		}
		case RSLD_L2G2.M_TRIPLE:
		{
			double off = RSLD_G3.N("TripleThreat", "proj_offset");
			for (int sd = -1; sd <= 1; sd += 2) RSLD_G3.Child(r, r.m.pos, a + sd * off, p, spd, 1.0, 1.0, self);
			RSLD_G3.Log(r, String.Format("triple threat: two more %s at +-%g deg", r.m.GetClassName(), off));
			break;
		}
		case RSLD_L2G2.M_SHORT:
		{
			// LegenDoom's reach: ReactionTime x its projectile's Speed (LDRocket : Rocket 20, LDPlasmaBall / LDBFGBall 25),
			// flown at our speed: the fuse is that reach / ours
			string ldc = r.kind == RSLD_G3.K_PLASMA ? "LDShortRangePlasmaBall" : (r.kind == RSLD_G3.K_BFG ? "LDShortRangeBFGBall" : "LDShortRangeRocket");
			class<Actor> lc = RSLD.AC(ldc);
			double ldSpd = lc ? GetDefaultByType(lc).Speed : 20;
			double reach = RSLD_G3.N("ShortRange", "reaction") * ldSpd;
			r.i1 = max(1, int(reach / max(1.0, spd) + 0.5));
			int n = int(RSLD_G3.N("ShortRange", "proj_n"));
			for (int i = 1; i < n; i++)
			{
				let c = RSLD_G3.Child(r, r.m.pos, a, p, spd, 1.0, 1.0, self);
				let cr = RSLD_G3.RiderOf(c);
				if (cr) cr.i1 = r.i1;
			}
			RSLD_G3.Log(r, String.Format("short range: %d %s on one line, bursting %d tics out (LegenDoom's reach %.0f = 5 x %s's speed %.0f)", n, r.m.GetClassName(), r.i1, reach, ldc, ldSpd));
			break;
		}
		}
	}

	override void RiderTick(RSLD_Rider r, bool bounced)
	{
		if (mode == RSLD_L2G2.M_SHORT && r.i1 > 0 && r.age >= r.i1 && r.m && r.m.bMISSILE) r.m.ExplodeMissile();
	}

	override void RiderDamage(RSLD_Shot s, RSLD_Hit h, RSLD_Rider r)
	{
		if (mode == RSLD_L2G2.M_CURSED && r && h.inflictor == r.m && h.target && h.target.bISMONSTER && !(h.flags & DMG_EXPLOSION)) r.b1 = true;
	}

	override void RiderDeath(RSLD_Rider r)
	{
		if (!r || r.sky) return;
		if (mode == RSLD_L2G2.M_EXPLOSIVE)
		{
			// rocket / grenade / BFG: 4 small blasts 32 out at 0/90/180/270 (LDExplosiveRocket); plasma: one (LDExplosivePlasmaBall)
			bool four = r.kind != RSLD_G3.K_PLASMA;
			int n = four ? int(RSLD_G3.N("Explosive", "rk_puffs")) : 1;
			double off = four ? RSLD_G3.N("Explosive", "rk_off") : 0;
			double a = r.m ? r.m.angle : 0;
			for (int i = 0; i < n; i++)
				RSLD_L2G2.Boom(r.s, r.last + (cos(a + 90 * i) * off, sin(a + 90 * i) * off, 0), i == 0);
			RSLD_G3.Log(r, String.Format("explosive: %d small blasts (15/64) where it burst", n));
		}
		else if (mode == RSLD_L2G2.M_CURSED && r.s && r.s.mo)
		{
			let mo = r.s.mo;
			if (r.b1) { RSLD.Give(mo, "LDCursedEffectHit"); RSLD_G3.Log(r, "cursed: a monster was hit: no cost"); }
			else if (RSLD.Has(mo, "LDCursedEffectHit") || RSLD.Has(mo, "LDEffectStackingCooldown")) RSLD_G3.Log(r, "cursed: missed, inside LegenDoom's 2-tic guard: no cost");
			else
			{
				RSLD.Give(mo, "LDEffectStackingCooldown");
				int hp = mo.health;
				mo.A_DamageSelf(int(RSLD_G3.N("Cursed", "self")), 'Suicide', DMSS_NOFACTOR | DMSS_NOPROTECT);
				RSLD_G3.Log(r, String.Format("cursed: missed: self damage %d (health %d -> %d)", int(RSLD_G3.N("Cursed", "self")), hp, mo.health));
			}
		}
	}
}
