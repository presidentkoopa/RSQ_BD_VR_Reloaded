// DEFLECTING (BD22 VR's own, Epic; NEW_EFFECTS.md 1): swat fireballs back with your gun. The barrel is a bat.
// While the gun is in a hand, a hostile projectile whose path THIS tic (its position to its position + its velocity:
// a fast one cannot slip between two tics) passes within REACH + its radius of the barrel (the controller to the drawn
// muzzle, 8 units past it; fists and the axe: the hand and 16 units past it) is turned around: it becomes the player's,
// flies where the barrel points (the player aims the return with his wrist), 1.25x as fast, 2x damage. A swing (the
// muzzle moved 6+ units in the last tic, about 6 m/s) makes it a home run: 1.6x as fast, 3x damage. A seeker seeks its
// own shooter.
// GUNS ONLY (slots 2-4): RSQ Melee owns swatting with your fists (Swat Back, the Guard's reflect) and ShieldSaw its plate's
// deflect (rsq_ubqseries WHO_OWNS_WHAT.md). A projectile one of them already sent back is the player's (its target), so
// it is never taken twice, whichever acts first. The handler's WorldTick runs before the thinkers, so the projectile is turned before it moves into you.
// Its damage is tagged to a pull of this effect (RSLD_Handler.Tag), so ModifyDamage sees it and no other legendary does.
// Cost: per tic per hand holding it, a distance test against each monster projectile in flight (RSLD3_Handler's list:
// projectiles are not in the blockmap).
class RSLD_Fx_Deflecting : RSLD_Effect
{
	const REACH = 10.0;
	const SWING = 6.0;
	Array<Actor> done;
	Array<int> mult;
	Vector3 lastTip[MAXPLAYERS * 2], prevTip[MAXPLAYERS * 2];
	int lastTic[MAXPLAYERS * 2];
	TextureID gold, white;
	RSLD3_Barrel b;

	override void Init() { gold = RSLD3_Gfx.Tex("R3PGA0"); white = RSLD3_Gfx.Tex("R3PWA0"); b = new("RSLD3_Barrel"); }

	// the closest distance between segments p0-p1 and q0-q1 (the classic clamped solve)
	static double SegDist(Vector3 p0, Vector3 p1, Vector3 q0, Vector3 q1)
	{
		Vector3 d1 = p1 - p0, d2 = q1 - q0, r = p0 - q0;
		double a = d1 dot d1, e = d2 dot d2, f = d2 dot r;
		double s = 0, t = 0;
		if (a <= 1e-6 && e <= 1e-6) return r.Length();
		if (a <= 1e-6) t = clamp(f / e, 0.0, 1.0);
		else
		{
			double c = d1 dot r;
			if (e <= 1e-6) s = clamp(-c / a, 0.0, 1.0);
			else
			{
				double bb = d1 dot d2, den = a * e - bb * bb;
				s = den > 1e-6 ? clamp((bb * f - c * e) / den, 0.0, 1.0) : 0.0;
				t = (bb * s + f) / e;
				if (t < 0) { t = 0; s = clamp(-c / a, 0.0, 1.0); }
				else if (t > 1) { t = 1; s = clamp((bb - c) / a, 0.0, 1.0); }
			}
		}
		return ((p0 + d1 * s) - (q0 + d2 * t)).Length();
	}

	static bool Hostile(Actor a, PlayerPawn mo)
	{
		if (!a || !a.bMISSILE || a.bNOINTERACTION || a.bDestroyed) return false;
		let o = a.target;
		return o && o != mo && !o.player && o.bIsMonster && !o.bFRIENDLY;
	}

	override void WhileHeld(RSLD_Held c)
	{
		let mo = c.mo;
		if (c.slot <= 1) return;	// fists, the axe, the chainsaw: swatting with your body is RSQ Melee's (and ShieldSaw's plate)
		if (!RSLD3_Barrel.Get(mo, c.hand, b)) return;
		int k = c.pn * 2 + c.hand;
		// the muzzle's speed: the last tic's move, or half of the last two (a headset pose can arrive late for one tic)
		double moved = 0;
		if (lastTic[k] == level.maptime - 1) moved = max((b.tip - lastTip[k]).Length(), (b.tip - prevTip[k]).Length() * 0.5);
		prevTip[k] = lastTic[k] == level.maptime - 1 ? lastTip[k] : b.tip;
		lastTip[k] = b.tip; lastTic[k] = level.maptime;
		Vector3 end = b.tip + b.dir * 8;
		let hl = RSLD3_Handler.Get();
		if (!hl) return;
		for (int i = hl.mis.Size() - 1; i >= 0; i--)
		{
			let a = hl.mis[i];
			if (!Hostile(a, mo) || done.Find(a) < done.Size()) continue;
			Vector3 m0 = a.pos + (0, 0, a.height * 0.5);
			if ((m0 - b.tip).Length() > 96 + a.vel.Length()) continue;	// the cheap test first
			double d = SegDist(m0, m0 + a.vel, b.base, end);
			if (d > REACH + a.radius) continue;
			Deflect(c, a, moved >= SWING, d, moved);
		}
	}

	void Deflect(RSLD_Held c, Actor a, bool homeRun, double d, double moved)
	{
		let mo = c.mo;
		let shooter = a.target;
		double sp = max(a.vel.Length(), a.Default.Speed);	// its own speed (a Dilating bubble may have slowed it)
		double ns = sp * (homeRun ? 1.6 : 1.25);
		Vector3 dir = b.dir;
		a.vel = dir * ns;
		a.speed = ns;
		a.angle = VectorAngle(dir.x, dir.y);
		a.pitch = -asin(clamp(dir.z, -1, 1));
		a.target = mo;
		if (a.bSEEKERMISSILE || a.tracer == mo) a.tracer = shooter;	// a Revenant's rocket goes home
		// the pull it now belongs to: this effect's, of this hand (its damage, its kills)
		let h = RSLD.H();
		if (h)
		{
			let s = new("RSLD_Shot");
			s.mo = mo; s.pn = c.pn; s.hand = c.hand; s.weapon = c.weapon; s.slot = c.slot; s.rarity = c.rarity;
			s.fx = self; s.effName = name; s.tic = level.maptime; s.lastTic = s.tic; s.pull = 0;
			h.Tag(a, s);
		}
		done.Push(a); mult.Push(homeRun ? 3 : 2);
		if (done.Size() > 48) { done.Delete(0); mult.Delete(0); }
		Vector3 at = a.pos + (0, 0, a.height * 0.5);
		RSLD3_Gfx.Burst(at, gold, homeRun ? 22 : 12, homeRun ? 6 : 4, 3, 12);
		RSLD3_Gfx.P(at, white, homeRun ? 28 : 18, 4, (0, 0, 0), 1.0, -4);
		a.A_StartSound(homeRun ? "BRKCLANG" : "world/ricochet" .. random(1, 3), CHAN_AUTO, CHANF_OVERLAP, 1.0);
		if (homeRun) mo.A_StartSound("Melee/SwingStrong", CHAN_AUTO, CHANF_OVERLAP, 0.8);
		Log(String.Format("%s %s (from %s, %.1f from the barrel, muzzle moved %.1f): back at %.1f a tic toward angle %.0f pitch %.0f, x%d damage",
			homeRun ? "HOME RUN" : "deflected", a.GetClassName(), shooter ? shooter.GetClassName() : 'nothing', d, moved, ns, a.angle, a.pitch, homeRun ? 3 : 2));
	}

	override void ModifyDamage(RSLD_Shot s, RSLD_Hit h)
	{
		let inf = h.inflictor;
		if (!inf) return;
		int i = done.Find(inf);
		if (i < done.Size()) h.mult *= mult[i];
	}
}
