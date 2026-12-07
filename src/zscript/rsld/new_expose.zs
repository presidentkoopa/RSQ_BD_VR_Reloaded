// EXPOSING (BD22 VR's own, Rare; NEW_EFFECTS.md 3): your first hit opens a glowing weak spot; shoot THAT point.
// A hit on a monster without a spot opens one on the side facing you (within 50 degrees of you, 35-85% of its height),
// on the surface of its hit box (Doom's boxes are square and never turn, so the point is where the line from its centre at
// that angle leaves the box), riding the monster as it turns (the angle is kept relative to the monster's). A round whose
// impact point (OnPelletEnd: where the trace or the True Bullets round met it) is within max(8, 45% of its radius) of the
// spot is a CRITICAL: +2x that round's damage (3x in all), gold sparks and a ring, and the spot opens elsewhere 12 tics
// later. At most 4 spots at once (the oldest closes); a spot closes after 10 s with no hit on its monster.
// Cost: one small actor per marked monster (at most 4), moved each tic by its own Tick.
class RSLD_Fx_Exposing : RSLD_Effect
{
	const MAXSPOTS = 4;
	const CRIT_MULT = 2.0;
	Array<RSLD3_WeakSpot> spots;
	TextureID gold, white;
	Vector3 lastAt;
	Actor lastThing;

	override void Init() { gold = RSLD3_Gfx.Tex("R3PGA0"); white = RSLD3_Gfx.Tex("R3PWA0"); }

	RSLD3_WeakSpot SpotOf(Actor t)
	{
		for (int i = spots.Size() - 1; i >= 0; i--)
		{
			if (!spots[i]) { spots.Delete(i); continue; }
			if (spots[i].tracer == t) return spots[i];
		}
		return null;
	}

	static double Tolerance(Actor t) { return max(8.0, t.radius * 0.45); }

	override void OnPelletEnd(RSLD_Shot s, RSLD_Pellet p, int res, Vector3 at, Actor thing)
	{
		if (res != RSLD.RES_MONSTER || !thing || !s.mo || at == (0, 0, 0)) return;
		lastAt = at; lastThing = thing;
		let sp = SpotOf(thing);
		if (sp)
		{
			sp.idle = 0;
			if (sp.hidden > 0) return;
			double d = (at - sp.pos).Length();
			double tol = Tolerance(thing);
			if (d > tol)
			{
				s.Log(String.Format("%s hit %.1f from its spot (critical within %.1f)", thing.GetClassName(), d, tol));
				return;
			}
			int bonus = max(1, int(p.damage * CRIT_MULT));
			int hp = thing.health;
			if (thing.health > 0)
			{
				let h = RSLD.H();
				if (h) h.inDamage = true;	// the bonus is this round's, not a new shot
				thing.DamageMobj(s.mo, s.mo, bonus, p.damageType, DMG_THRUSTLESS);
				if (h) h.inDamage = false;
			}
			RSLD3_Gfx.Burst(sp.pos, gold, 18, 4.5, 3.5, 14);
			RSLD3_Gfx.P(sp.pos, white, 22, 5, (0, 0, 0), 1.0, -3);
			if (thing) RSLD3_Gfx.Ring(sp.pos, 10, gold, 12, 3, 8, 90, thing.AngleTo(s.mo) + 90);
			s.mo.A_StartSound("BRKCLANG", CHAN_AUTO, CHANF_OVERLAP, 0.7);
			s.Log(String.Format("CRITICAL on %s: %.1f from the spot (within %.1f): +%d (health %d -> %d)", thing.GetClassName(), d, tol, bonus, hp, thing ? thing.health : 0));
			if (thing && thing.health > 0) sp.Reopen(s.mo, 12);
			else sp.Destroy();
			return;
		}
		if (thing.health <= 0 || !thing.bIsMonster) return;
		if (spots.Size() >= MAXSPOTS) { if (spots[0]) spots[0].Destroy(); spots.Delete(0); }
		let ns = RSLD3_WeakSpot(Actor.Spawn("RSLD3_WeakSpot", thing.pos));
		if (!ns) return;
		ns.tracer = thing;
		ns.Reopen(s.mo, 0);
		spots.Push(ns);
		s.Log(String.Format("weak spot opened on %s (%d spots)", thing.GetClassName(), spots.Size()));
	}

	// rig probe (rsld3_spotat): the spot of the last monster hit moved onto the last impact point (proves the critical)
	void ProbeSpotAtLast()
	{
		let sp = SpotOf(lastThing);
		if (!sp || !lastThing) { Console.Printf("RSLD3 probe: no spot on the last monster hit"); return; }
		Vector3 d = lastAt - lastThing.pos;
		sp.relAngle = VectorAngle(d.x, d.y) - lastThing.angle;
		sp.relZ = d.z;
		sp.hidden = 0;
		sp.Follow();
		Console.Printf("RSLD3 probe: the spot on %s moved to the last impact (%.1f %.1f %.1f), now at (%.1f %.1f %.1f)", lastThing.GetClassName(), lastAt.x, lastAt.y, lastAt.z, sp.pos.x, sp.pos.y, sp.pos.z);
	}
}

// the glowing spot: rides its monster (tracer) on the surface of its box
class RSLD3_WeakSpot : Actor
{
	double relAngle, relZ;
	int hidden, idle;

	Default
	{
		+NOINTERACTION
		+NOBLOCKMAP
		+NOGRAVITY
		+FORCEXYBILLBOARD
		+BRIGHT
		RenderStyle "Add";
		Alpha 0.95;
		Scale 0.5;
	}

	// a new place on the side facing the player, shown after `delay` tics
	void Reopen(Actor from, int delay)
	{
		let t = tracer;
		if (!t) return;
		double toward = from ? t.AngleTo(from) : t.angle;
		relAngle = toward + frandom(-50, 50) - t.angle;
		relZ = t.height * frandom(0.35, 0.85);
		hidden = delay;
		idle = 0;
		Follow();
	}

	void Follow()
	{
		let t = tracer;
		if (!t) return;
		double wa = t.angle + relAngle;
		double c = cos(wa), s = sin(wa);
		double k = t.radius / max(abs(c), abs(s));	// the box edge along that angle
		SetOrigin(t.pos + (c * k, s * k, min(relZ, t.height)), true);
	}

	override void Tick()
	{
		let t = tracer;
		if (!t || t.health <= 0 || ++idle > 350) { Destroy(); return; }
		Follow();
		if (hidden > 0) hidden--;
		bINVISIBLE = hidden > 0;
		if (!bINVISIBLE) { frame = (level.maptime / 6) % 2; scale = (0.5, 0.5) * (frame ? 0.85 : 1.0); }
	}

	States
	{
	Spawn:
		R3WS A -1 Bright;
		Stop;
	}
}
