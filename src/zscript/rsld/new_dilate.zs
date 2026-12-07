// DILATING (BD22 VR's own, Epic; NEW_EFFECTS.md 6): a kill opens a bubble of slowed time where it died. Inside it
// monsters and their fireballs crawl, so you can step around them, Matrix-style.
// A kill opens a sphere (radius 192, 3 s) at the victim. Inside it every monster acts at 1/3 speed: its state holds 2 tics
// of every 3 (a.tics + 1), so its walking (A_Chase moves once per state), its animation and its attacks all slow
// together; and every hostile projectile flies at 1/4 speed (velocity and speed, so a seeker's own steering stays
// slow), restored when it leaves or the bubble closes. The player and his own shots are never slowed (comfort, and the
// point). At most 2 bubbles; a third closes the oldest. BD22's SLOWON / SLOWOFF.
// A PLACE, not the world's clock: RSQ SlowMo owns slowing time for everyone; while its slow motion runs the bubble adds
// nothing (it waits, still drawn), so the two never stack.
// Cost: one thinker per bubble: one BlockThingsIterator of radius 192 a tic (monsters), a pass over the monsters'
// projectiles in flight (RSLD3_Handler's list); 68 particles every 4 tics (three rings).
class RSLD_Fx_Dilating : RSLD_Effect
{
	Array<RSLD3_Bubble> live;
	TextureID violet;

	override void Init() { violet = RSLD3_Gfx.Tex("R3PVA0"); }

	override void OnKill(RSLD_Shot s, RSLD_Hit h)
	{
		let t = h.target;
		if (!t || !s.mo) return;
		for (int i = live.Size() - 1; i >= 0; i--) if (!live[i]) live.Delete(i);
		if (live.Size() >= 2) { live[0].Close(); live.Delete(0); }
		let bb = new("RSLD3_Bubble");
		bb.c = t.pos + (0, 0, t.height * 0.5);
		bb.mo = s.mo; bb.life = RSLD3_Bubble.LIFETICS; bb.tex = violet; bb.fx = self;
		live.Push(bb);
		s.mo.A_StartSound("SLOWON", CHAN_AUTO, CHANF_OVERLAP, 0.8);
		RSLD3_Gfx.Ring(bb.c, RSLD3_Bubble.R * 0.3, violet, 16, 6, 10, 0, 0);
		s.Log(String.Format("bubble opened where %s died (%.0f %.0f %.0f), %d live", t.GetClassName(), bb.c.x, bb.c.y, bb.c.z, live.Size()));
	}
}

class RSLD3_Bubble : Thinker
{
	const R = 192.0;
	const LIFETICS = 105;
	Vector3 c;
	PlayerPawn mo;
	int life, age, peakMon, peakMis;
	bool wasDeferred;
	TextureID tex;
	RSLD_Effect fx;
	Array<Actor> slowed;	// projectiles we slowed (x 1/4): put back to speed when they leave

	override void Tick()
	{
		if (--life <= 0) { Close(); return; }
		age++;
		int nMon = 0, nMis = 0;
		// RSQ SlowMo owns slowing the world's time (WHO_OWNS_WHAT.md, rsm_pulse / "slowmo.active"): while its slow motion
		// runs, the bubble adds none of its own (no slow on a slow); it shows, and takes over again when SlowMo's ends
		let sm = RSVR_Lookup.Find("RSQSM_Service").Next();
		bool deferred = sm && sm.GetInt("slowmo.active", "", 0, 0, null) == 1;
		if (deferred != wasDeferred && fx) fx.Log(deferred ? "RSQ SlowMo's slow motion runs: the bubble holds its own" : "RSQ SlowMo's slow motion ended: the bubble slows again");
		wasDeferred = deferred;
		if (deferred && slowed.Size()) { for (int i = 0; i < slowed.Size(); i++) if (RSLD3_Handler.HostileMissile(slowed[i])) { slowed[i].vel *= 4; slowed[i].speed *= 4; } slowed.Clear(); }
		bool hold = !deferred && (level.maptime % 3) != 0;	// 2 tics of 3 held
		let it = BlockThingsIterator.CreateFromPos(c.x, c.y, c.z - R, R * 2, R, false);
		while (it.Next())
		{
			let a = it.thing;
			if (!a || a.player || a.bMISSILE || (a.pos + (0, 0, a.height * 0.5) - c).Length() > R) continue;
			if (!a.bIsMonster || a.health <= 0 || a.bFRIENDLY) continue;
			if (hold && a.tics > 0) a.tics++;
			nMon++;
			if ((age & 7) == 0) RSLD3_Gfx.P(a.pos + (frandom(-a.radius, a.radius), frandom(-a.radius, a.radius), frandom(0, a.height)), tex, 4, 12, (0, 0, 0.3), 0.7);
		}
		// the monsters' projectiles (not in the blockmap: RSLD3_Handler lists them) slow to 1/4 as they come in
		let hl = RSLD3_Handler.Get();
		if (hl) for (int i = 0; i < hl.mis.Size(); i++)
		{
			let a = hl.mis[i];
			if (deferred || !RSLD3_Handler.HostileMissile(a) || (a.pos + (0, 0, a.height * 0.5) - c).Length() > R) continue;
			nMis++;
			if (slowed.Find(a) < slowed.Size()) continue;
			a.vel *= 0.25; a.speed *= 0.25;
			slowed.Push(a);
			if (fx && RSLD.Debug()) fx.Log(String.Format("%s slowed to %.1f a tic", a.GetClassName(), a.vel.Length()));
		}
		// projectiles that left: full speed again
		for (int i = slowed.Size() - 1; i >= 0; i--)
		{
			let a = slowed[i];
			if (!a) { slowed.Delete(i); continue; }
			if (!RSLD3_Handler.HostileMissile(a)) { slowed.Delete(i); continue; }	// deflected: the player's now, at its own speed
			if ((a.pos + (0, 0, a.height * 0.5) - c).Length() > R + 8) { a.vel *= 4; a.speed *= 4; slowed.Delete(i); }
		}
		peakMon = max(peakMon, nMon); peakMis = max(peakMis, nMis);
		// the sphere: its equator and a turning ring across it, every 4 tics
		if ((age & 3) == 0) Shell();
	}

	// the sphere: its equator and two rings across it turning, so it reads as a ball of air in 3D. No particle within
	// 64 units of the player's eyes (VR: a glow in the face), so standing inside it does not blind you.
	void Shell()
	{
		double fade = life < 20 ? life / 20.0 : 1.0;
		Vector3 eye = mo ? (mo.pos.x, mo.pos.y, mo.player ? mo.player.viewz : mo.pos.z + 41) : c;
		for (int k = 0; k < 3; k++)	// (not r: names are case-blind, r would hide the radius R)
		{
			int n = k == 0 ? 28 : 20;
			double tilt = k == 0 ? 0 : 65, yaw = k == 0 ? 0 : (k == 1 ? age * 3 : age * 3 + 90);
			for (int i = 0; i < n; i++)
			{
				double a = 360.0 * i / n + age * 2;
				double x = cos(a) * R, y = sin(a) * R;
				double cy = cos(yaw), sy = sin(yaw);
				Vector3 p = c + (x * cy - y * sy * cos(tilt), x * sy + y * cy * cos(tilt), y * sin(tilt));
				if ((p - eye).Length() < 64) continue;
				RSLD3_Gfx.P(p, tex, (k == 0 ? 10 : 7) * fade + 1, 6, (0, 0, 0), 0.8);
			}
		}
	}

	void Close()
	{
		for (int i = 0; i < slowed.Size(); i++) if (RSLD3_Handler.HostileMissile(slowed[i])) { slowed[i].vel *= 4; slowed[i].speed *= 4; }
		slowed.Clear();
		if (mo) mo.A_StartSound("SLOWOFF", CHAN_AUTO, CHANF_OVERLAP, 0.6);
		if (fx) fx.Log(String.Format("bubble closed after %d tics: at most %d monster(s) and %d projectile(s) slowed at once", age, peakMon, peakMis));
		Destroy();
	}
}
