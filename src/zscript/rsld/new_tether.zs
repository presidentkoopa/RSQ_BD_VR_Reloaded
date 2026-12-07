// TETHERING (BD22 VR's own, Epic; NEW_EFFECTS.md 2): a harpoon line from your gun to what you shot; yank the gun back
// and the monster comes flying to you.
// A pull that damages a monster ties a glowing line from the muzzle to its chest (one line per hand; a new hit moves it).
// It lasts 5 s, and breaks past 1024 units, out of sight for a second, or when the monster dies.
// THE YANK: the muzzle moves 9+ units in 3 tics AWAY from the monster (a sharp pull back, about 3 m/s). The monster is
// thrown at the player on a short arc (speed = distance / 18, 6 to 24 a tic, 7 up; x 400 / mass past mass 400, at
// least 4), forced into its pain state, and for 35 tics after, this hand's hits on it do 2x (catch and blast). A boss or
// a mass of 1000+ does not move: it flinches. The player's camera never moves (owner: nothing moves the VR camera).
// Flat play: the yank comes by itself 20 tics after the line attaches.
// Cost: per live line, up to 25 particles every 2 tics; per tic while held, the muzzle's distance from 3 tics ago.
class RSLD_Fx_Tethering : RSLD_Effect
{
	const LIFETICS = 175;
	const REACH_MAX = 1024;
	const YANK_DIST = 9.0;
	const BONUS_TICS = 35;
	Actor line[MAXPLAYERS * 2];
	int lineTic[MAXPLAYERS * 2], tieTic[MAXPLAYERS * 2], unseen[MAXPLAYERS * 2];
	Actor caught[MAXPLAYERS * 2];
	int caughtTic[MAXPLAYERS * 2];
	Vector3 tipHist[MAXPLAYERS * 2 * 4];
	int histTic[MAXPLAYERS * 2];
	TextureID orange, white;
	RSLD3_Barrel b;

	override void Init() { orange = RSLD3_Gfx.Tex("R3POA0"); white = RSLD3_Gfx.Tex("R3PWA0"); b = new("RSLD3_Barrel"); }

	static bool Tieable(Actor t) { return t && t.bIsMonster && t.health > 0 && !t.bFRIENDLY && !t.player; }

	override void OnHit(RSLD_Shot s, RSLD_Hit h)
	{
		let t = h.target;
		if (!s.mo || !Tieable(t) || h.killed) return;
		int k = s.pn * 2 + s.hand;
		if (line[k] == t) { lineTic[k] = level.maptime; return; }	// hit again: the line is fresh
		line[k] = t; lineTic[k] = level.maptime; tieTic[k] = level.maptime; unseen[k] = 0;
		s.mo.A_StartSound("Chainsaw/Zip", CHAN_AUTO, CHANF_OVERLAP, 0.5);
		s.Log(String.Format("line tied to %s (%.0f units)", t.GetClassName(), s.mo.Distance3D(t)));
	}

	override void ModifyDamage(RSLD_Shot s, RSLD_Hit h)
	{
		int k = s.pn * 2 + s.hand;
		if (h.target && caught[k] == h.target && level.maptime - caughtTic[k] <= BONUS_TICS)
		{
			h.mult *= 2.0;
			if (RSLD.Debug()) s.Log(String.Format("caught %s: x2", h.target.GetClassName()));
		}
	}

	override void WhileHeld(RSLD_Held c)
	{
		let mo = c.mo;
		int k = c.pn * 2 + c.hand;
		if (!RSLD3_Barrel.Get(mo, c.hand, b)) return;
		// the muzzle's last 4 places (a tic each)
		int slot = (level.maptime & 3);
		if (histTic[k] != level.maptime - 1) for (int i = 0; i < 4; i++) tipHist[k * 4 + i] = b.tip;
		tipHist[k * 4 + slot] = b.tip;
		histTic[k] = level.maptime;
		let t = line[k];
		if (!t) return;
		if (!Tieable(t) || level.maptime - lineTic[k] > LIFETICS || mo.Distance3D(t) > REACH_MAX) { Snap(k, "broke"); return; }
		if (!mo.CheckSight(t, SF_IGNOREVISIBILITY)) { if (++unseen[k] > 35) { Snap(k, "lost sight"); return; } }
		else unseen[k] = 0;
		Vector3 chest = t.pos + (0, 0, t.height * 0.6);
		if (level.maptime & 1) DrawLine(b.tip, chest, 1.0 - (level.maptime - lineTic[k]) / double(LIFETICS));
		bool yank;
		double back = 0;
		if (b.vr)
		{
			Vector3 moved = b.tip - tipHist[k * 4 + ((slot + 1) & 3)];	// now minus 3 tics ago
			Vector3 to = chest - b.tip;
			double l = to.Length();
			if (l > 0) back = -(moved dot (to / l));
			yank = back >= YANK_DIST && level.maptime - tieTic[k] >= 4;	// not the kick of the shot that tied it
		}
		else yank = level.maptime - tieTic[k] >= 20;
		if (yank) Yank(c, k, t, back);
	}

	void DrawLine(Vector3 a, Vector3 z, double fresh)
	{
		Vector3 d = z - a;
		double l = d.Length();
		double sag = min(28.0, l * 0.06);	// a line hangs a little, and less as it is pulled tight
		int n = clamp(int(l / 16), 6, 24);
		for (int i = 0; i <= n; i++)
		{
			double f = double(i) / n;
			Vector3 p = a + d * f - (0, 0, sag * sin(180.0 * f));
			RSLD3_Gfx.P(p, orange, i == n ? 7 : 4, 3, (0, 0, 0), 0.5 + 0.5 * fresh);
		}
	}

	void Snap(int k, string why)
	{
		let t = line[k];
		if (t) RSLD3_Gfx.Burst(t.pos + (0, 0, t.height * 0.6), orange, 6, 2, 2.5, 8);
		line[k] = null;
		if (RSLD.Debug()) Console.Printf("RSLD %d Tethering: line %s", level.maptime, why);
	}

	void Yank(RSLD_Held c, int k, Actor t, double back)
	{
		let mo = c.mo;
		Vector3 chest = t.pos + (0, 0, t.height * 0.6);
		line[k] = null;
		if (t.bBOSS || t.mass >= 1000)
		{
			t.TriggerPainChance('None', true);
			RSLD3_Gfx.Burst(chest, orange, 10, 3, 3, 10);
			Log(String.Format("yank (%.1f back): %s is too heavy (mass %d): it flinches", back, t.GetClassName(), t.mass));
			return;
		}
		Vector2 dv = mo.pos.xy - t.pos.xy;
		double dist = dv.Length();
		if (dist < 1) return;
		double v = clamp(dist / 18.0, 6.0, 24.0);
		if (t.mass > 400) v = max(4.0, v * 400.0 / t.mass);
		dv /= dist;
		t.vel = (dv.x * v, dv.y * v, 7);
		t.angle = t.AngleTo(mo);
		t.TriggerPainChance('None', true);
		caught[k] = t; caughtTic[k] = level.maptime;
		// the line whips in: a burst at the monster and the line drawn bright once
		DrawLine(b.tip, chest, 1.0);
		RSLD3_Gfx.Burst(chest, orange, 12, 3, 3, 10);
		RSLD3_Gfx.P(chest, white, 20, 4, (0, 0, 0), 1.0, -3);
		mo.A_StartSound("Melee/SwingStrong", CHAN_AUTO, CHANF_OVERLAP, 0.9);
		Log(String.Format("YANK (%.1f back%s): %s (mass %d) thrown at the player from %.0f units at %.1f a tic", back, b.vr ? "" : ", flat play: by itself", t.GetClassName(), t.mass, dist, v));
	}
}
