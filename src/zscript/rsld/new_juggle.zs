// JUGGLING (BD22 VR's own, Uncommon; NEW_EFFECTS.md 5): shoot them into the air and keep them there.
// A hit lifts a monster that can be lifted (not a boss, mass under 1000, not a flyer): its upward speed becomes at least
// 0.35 x the pull's damage to it x 100 / its mass, 3 to 9 units a tic. Doom's walkers cannot walk while off the ground
// (P_Move), so a juggled monster hangs helpless until it lands. While it is in the air your hits do 1.5x and lift it again.
// Not RSQ Melee's Juggle (a glove's uppercut, re-lifted by punches; Gun Bonsai VR's upgrade): that one is the fists'; this
// is the guns'. A monster Melee launched is left to Melee while it flies (MeleeLaunched).
// Cost: nothing per tic; a handful of particles on a lift.
class RSLD_Fx_Juggling : RSLD_Effect
{
	const LIFT_K = 0.35;
	const LIFT_MIN = 3.0;
	const LIFT_MAX = 9.0;
	const AIR_MULT = 1.5;
	const MAX_MASS = 1000;

	// the monsters lifted, and this tic's damage to each (a shotgun's pellets lift once, by their sum)
	Array<Actor> mon;
	Array<int> tic, sum, lifted;
	TextureID dust;

	override void Init() { dust = RSLD3_Gfx.Tex("R3PWA0"); }

	static bool Liftable(Actor t)
	{
		return t && t.bIsMonster && !t.player && !t.bBOSS && t.mass < MAX_MASS && !t.bNOGRAVITY && !t.bFLOAT && !t.bFRIENDLY;
	}

	static bool Airborne(Actor t) { return t && t.pos.z > t.floorz + 4 && !t.bONMOBJ; }

	int Slot(Actor t)
	{
		for (int i = 0; i < mon.Size(); i++) if (mon[i] == t) return i;
		for (int i = mon.Size() - 1; i >= 0; i--) if (!mon[i] || mon[i].health <= 0) { mon.Delete(i); tic.Delete(i); sum.Delete(i); lifted.Delete(i); }
		if (mon.Size() >= 24) { mon.Delete(0); tic.Delete(0); sum.Delete(0); lifted.Delete(0); }
		mon.Push(t); tic.Push(-1); sum.Push(0); lifted.Push(-1000);
		return mon.Size() - 1;
	}

	// RSQ Melee owns the uppercut's launch and its Juggle (Melee/zscript/rsqml/launch.zs): a monster a glove of this player
	// launched and that is still in the air is Melee's, and Juggling leaves it alone (asked by name, "launch.age")
	static bool MeleeLaunched(Actor t, int pn)
	{
		let sv = RSVR_Lookup.Find("RSQML_Service").Next();
		return sv && sv.GetInt("launch.age", "", pn, 0, t) >= 0;
	}

	override void ModifyDamage(RSLD_Shot s, RSLD_Hit h)
	{
		let t = h.target;
		if (!Liftable(t) || !Airborne(t) || MeleeLaunched(t, s.pn)) return;
		// only one we lifted (a monster on a ledge is not juggled)
		for (int i = 0; i < mon.Size(); i++)
			if (mon[i] == t && level.maptime - lifted[i] < 105)
			{
				h.mult *= AIR_MULT;
				return;
			}
	}

	override void OnHit(RSLD_Shot s, RSLD_Hit h)
	{
		let t = h.target;
		if (!Liftable(t) || h.killed || t.health <= 0 || MeleeLaunched(t, s.pn)) return;
		int i = Slot(t);
		if (tic[i] != level.maptime) { tic[i] = level.maptime; sum[i] = 0; }
		sum[i] += h.damage;
		double vz = clamp(LIFT_K * sum[i] * 100.0 / max(t.mass, 50), LIFT_MIN, LIFT_MAX);
		if (t.vel.z >= vz) return;
		bool ground = !Airborne(t);
		t.vel.z = vz;
		lifted[i] = level.maptime;
		if (ground)
		{
			// a puff of dust at its feet, thrown out flat
			for (int k = 0; k < 10; k++)
			{
				double an = k * 36 + frandom(-10, 10);
				RSLD3_Gfx.P(t.pos + (0, 0, 2), dust, 5, 14, (cos(an) * 2.5, sin(an) * 2.5, 0.4), 0.6, 0.3);
			}
		}
		if (RSLD.Debug()) s.Log(String.Format("%s %s: up %.1f (damage %d this tic, mass %d)", ground ? "lifts" : "keeps up", t.GetClassName(), vz, sum[i], t.mass));
	}
}
