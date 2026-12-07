// CONDUCTING (BD22 VR's own, Rare; NEW_EFFECTS.md 4): lightning leaps from your muzzle through the crowd.
// A pull's first hit on a monster arcs on to the nearest other hostile monster within 320 units that the last one can
// see, then on from there: 3 jumps, 3 tics apart (so the eye can follow it), for 60% / 45% / 30% of that first hit's
// damage (at least 4), never the same monster twice. One chain per hand per 6 tics (a minigun does not chain every
// round). The jump's damage is BD22's Plasma type: BD22's monsters die their plasma deaths (Death.Plasma) to it.
// Cost: one BlockThingsIterator (radius 320) per jump; a particle every 4 units of bolt (80 for a 320-unit jump, 5 tics);
// no lights, no actors.
class RSLD_Fx_Conducting : RSLD_Effect
{
	const GAP = 6;
	int last[MAXPLAYERS * 2];
	TextureID tex;

	override void Init() { tex = RSLD3_Gfx.Tex("R3PCA0"); }

	override void OnHit(RSLD_Shot s, RSLD_Hit h)
	{
		let t = h.target;
		if (!s.mo || s.b1 || !t || !t.bIsMonster || t.bFRIENDLY) return;
		int k = s.pn * 2 + s.hand;
		if (level.maptime - last[k] < GAP && last[k] > 0) return;
		s.b1 = true;	// this pull has chained
		last[k] = level.maptime;
		// the bolt from the gun to the first target, when the hit lands with the shot (hitscan; a True Bullets round on
		// arrival 1-2 tics later still draws it: the gun is where the player sees it)
		if (level.maptime - s.tic <= 2)
		{
			let b = new("RSLD3_Barrel");
			if (RSLD3_Barrel.Get(s.mo, s.hand, b)) RSLD3_Gfx.Bolt(b.tip, t.pos + (0, 0, t.height * 0.55), tex, 5, 4);
		}
		let c = new("RSLD3_Chain");
		c.mo = s.mo; c.cur = t; c.base = h.damage; c.wait = 3; c.tex = tex; c.fx = self;
		c.done.Push(t);
		s.Log(String.Format("chain starts at %s (hit %d)", t.GetClassName(), h.damage));
	}
}

class RSLD3_Chain : Thinker
{
	const RANGE = 320;
	static const double FRAC[] = { 0.60, 0.45, 0.30 };
	PlayerPawn mo;
	Actor cur;
	Array<Actor> done;
	int base, step, wait;
	TextureID tex;
	RSLD_Effect fx;

	override void Tick()
	{
		if (!mo || !cur) { Destroy(); return; }
		if (--wait > 0) return;
		// the nearest monster this one can see that the chain has not touched
		Actor best; double bd = RANGE + 1;
		let it = BlockThingsIterator.Create(cur, RANGE);
		while (it.Next())
		{
			let a = it.thing;
			if (!a || a == cur || !a.bIsMonster || !a.bSHOOTABLE || a.health <= 0 || a.bFRIENDLY || a.player) continue;
			if (done.Find(a) < done.Size()) continue;
			double d = cur.Distance3D(a);
			if (d >= bd || !cur.CheckSight(a, SF_IGNOREVISIBILITY)) continue;
			best = a; bd = d;
		}
		if (!best) { if (fx) fx.Log(String.Format("chain ends after %d jump(s): nothing in reach of %s", step, cur.GetClassName())); Destroy(); return; }
		int dmg = max(4, int(base * FRAC[step]));
		RSLD3_Gfx.Bolt(cur.pos + (0, 0, cur.height * 0.55), best.pos + (0, 0, best.height * 0.55), tex, 8, 5);
		best.A_StartSound("Sparks/Sound" .. random(1, 4), CHAN_AUTO, CHANF_OVERLAP, 0.8);
		int hp = best.health;
		let h = RSLD.H();
		if (h) h.inDamage = true;	// the handler's hooks stay out: a jump is not a new shot (no chain from a chain)
		best.DamageMobj(mo, mo, dmg, 'Plasma', DMG_THRUSTLESS);
		if (h) h.inDamage = false;
		if (fx) fx.Log(String.Format("jump %d: %s -> %s, %.0f units, %d damage (health %d -> %d)", step + 1, cur.GetClassName(), best.GetClassName(), bd, dmg, hp, best ? best.health : 0));
		done.Push(best);
		cur = best;
		step++;
		wait = 3;
		if (step >= 3) Destroy();
	}
}
