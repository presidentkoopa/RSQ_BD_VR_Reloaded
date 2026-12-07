// Lane L2 (2026-12-07): LegenDoom's chainsaw effects on the flame guns of its Chainsaw slot.
//
// 2.0.5o put BD22's Flamethrower and Flame Cannon (and their Dual / Purist copies) in LegenDoom's Chainsaw slot
// (data.zs Family "1|Flamethrower2", "1|FlameCannon"...), so a legendary of that slot can be one of them. The slot's own
// effects were written for the VR saw's cut (a melee strike: ld_g7_fx.zs Saw(s)), and a flame gun fires projectiles:
// on the rig (sweep 2026-12-07, alt_0) Lacerating, Extended, Imaginary, TwinShot, TripleThreat, Explosive and Blastwave
// did nothing on either flame gun. Each now does on the flames what LegenDoom's chainsaw does with each A_Saw tic:
//   Lacerating    the same ramp on what you keep burning          Chainsaw.dec FireLacerating (LDLaceratingCounter)
//   TwinShot      flames hit twice (x2)                            Chainsaw.dec:1401 (two A_Saw a frame)
//   TripleThreat  each burst also throws flames at +-15 deg        Chainsaw.dec:1384 (A_FireBullets +-15)
//   Explosive     a small LegenDoom blast on what burns, as each   RareSpecialEffects.dec LDExplosiveChainsawPuff
//                 saw puff (2 tics apart: our saw's cut rate)
//   Blastwave     LegenDoom's saw blastwave from the muzzle while  CommonSpecialEffects.dec:1664 LDBlastwaveChainsaw
//                 firing (2 tics apart)                            (A_Explode(20, 96))
//   Extended      flames fly farther: x2 their speed (LegenDoom's  Chainsaw.dec:1230 (A_Saw range 256 where 65); capped
//                 saw reach is x3.94; past x2 the flames outrun     at x2 here
//                 their own burn visuals)
//   Imaginary     flames start at what the barrel points at, up    Chainsaw.dec:1442 (A_Saw range 512)
//                 to LegenDoom's 512
// RazorEdge ("doesn't move the player when attacking") is already true of a flame gun: it never turns or pulls you.

class RSLD_L2Flame play
{
	const GAP = 2;	// tics between a flame gun's saw-tic effects (BD22 VR's saw cuts every 2 tics: rsvr/melee.zs)

	// a pull of a Chainsaw-slot gun that fires projectiles (a flame gun), not the saw's cut
	static bool Flame(RSLD_Shot s) { return s && !s.melee && s.slot == 1; }

	// a flame gun's own projectile (BD22's flame classes; never our helpers or LegenDoom's)
	static bool Own(Actor m)
	{
		if (!m || !m.bMISSILE) return false;
		string n = m.GetClassName();
		return n.Left(4) != "RSLD" && n.Left(2) != "LD" && m.GetMissileDamage(0, 1) > 0;
	}

	// a hit of the flames themselves (not our blasts)
	static bool FlameHit(RSLD_Shot s, RSLD_Hit h)
	{
		return Flame(s) && h.target && h.target.bISMONSTER && h.damage > 0 && !RSLD_G2.Ours(h.inflictor) && !(h.inflictor is "RSLD_G2_Blastwave");
	}

	// TripleThreat: copies of a flame at +-off deg (once a pull: one pair a tic, not one per flame of the burst)
	static void Triple(RSLD_Shot s, Actor m, double off)
	{
		if (s.b2 || !Own(m)) return;
		s.b2 = true;
		double sp = m.vel.Length();
		double a = VectorAngle(m.vel.x, m.vel.y), p = -atan2(m.vel.z, max(0.001, m.vel.xy.Length()));
		for (int sd = -1; sd <= 1; sd += 2)
		{
			let c = Actor.Spawn(m.GetClass(), m.pos, NO_REPLACE);
			if (!c) continue;
			c.target = s.mo;
			c.angle = a + sd * off; c.pitch = p;
			c.Vel3DFromAngle(sp, c.angle, p);
			s.TagMissile(c);
		}
		if (RSLD.Debug()) s.Log(String.Format("triple threat: %s also at +-%g deg", m.GetClassName(), off));
	}

	// Extended: the flame flies faster (farther in its life)
	static void Farther(RSLD_Shot s, Actor m, double ratio)
	{
		if (!Own(m)) return;
		double k = min(ratio, 2.0);
		m.vel *= k;
		if (!s.b2) { s.b2 = true; s.Log(String.Format("extended: flames x%.2f speed (LegenDoom's saw reach x%.2f, capped at x2)", k, ratio)); }
	}

	// Imaginary: the flame starts at what the barrel points at, up to range
	static void Mind(RSLD_Shot s, Actor m, double range)
	{
		if (!Own(m) || !s.mo) return;
		double a = VectorAngle(m.vel.x, m.vel.y), p = -atan2(m.vel.z, max(0.001, m.vel.xy.Length()));
		FLineTraceData tr;
		bool hit = m.LineTrace(a, range, p, TRF_THRUSPECIES, 0, 0, 0, tr);
		if (!hit || tr.HitType != TRACE_HitActor || !tr.HitActor || !tr.HitActor.bISMONSTER || tr.HitActor.health <= 0 || tr.HitActor == s.mo) return;
		let t = tr.HitActor;
		Vector3 dir = (cos(p) * cos(a), cos(p) * sin(a), -sin(p));
		Vector3 at = tr.HitLocation - dir * (m.radius + 4);
		m.SetOrigin(at, false);
		if (!s.b2) { s.b2 = true; s.Log(String.Format("imaginary (silent): flames start at %s, %.0f out", t.GetClassName(), (at - s.mo.pos).Length())); }
	}
}
