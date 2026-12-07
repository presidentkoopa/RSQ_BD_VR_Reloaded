// HARVESTING (BD22 VR's own, Rare; NEW_EFFECTS.md 7): kills leave soul shards orbiting your gun hand; the next hit sends
// them all into the target.
// A kill with the gun sends a teal shard from the body to the hand that fired (it flies there, you watch it come), where
// it orbits the controller around the barrel's axis, 6 units out: at most 3 per hand. The stock is read by looking at
// your own wrist, no HUD. The next pull that hits a living monster launches every orbiting shard from the hand at it,
// 3 tics apart: each homes in and does 15 (Plasma type: BD22's plasma deaths); a shard whose target died seeks the
// nearest monster within 384 of it once, else it fades. Shards wait, hidden, while another gun is in that hand; they
// are lost on death or a new map (they are the fight's, not the gun's).
// Overlap: RSQ VisualRewards' Kill Rewards also fly bits from kills to you, as pickups (health, armour, ammo, gold); a
// shard is an attack kept in the hand, a different colour, and goes to the hand, not the body.
// Cost: at most 3 small actors per hand, each moved once a tic; 1 trail particle a tic while one flies.
class RSLD_Fx_Harvesting : RSLD_Effect
{
	const MAXSHARDS = 3;
	const SHARD_DMG = 15;
	Array<RSLD3_Shard> shards;
	Vector3 anchor[MAXPLAYERS * 2], axis[MAXPLAYERS * 2];
	int anchorTic[MAXPLAYERS * 2];
	TextureID teal, white;

	override void Init() { teal = RSLD3_Gfx.Tex("R3SHA0"); white = RSLD3_Gfx.Tex("R3PWA0"); }

	int Count(int pn, int hand, bool orbiting)
	{
		int n = 0;
		for (int i = shards.Size() - 1; i >= 0; i--)
		{
			let sh = shards[i];
			if (!sh) { shards.Delete(i); continue; }
			if (sh.pn == pn && sh.hand == hand && sh.mode != RSLD3_Shard.FLYING && (!orbiting || sh.mode == RSLD3_Shard.ORBIT)) n++;
		}
		return n;
	}

	// where the hand is (WhileHeld, every tic the gun is in it): the shards orbit this
	override void WhileHeld(RSLD_Held c)
	{
		int k = c.pn * 2 + c.hand;
		Vector3 at, dir;
		[at, dir] = RSLD3_Barrel.Hand(c.mo, c.hand);
		anchor[k] = at; axis[k] = dir;
		anchorTic[k] = level.maptime;
	}

	bool AnchorLive(int k) { return level.maptime - anchorTic[k] <= 1; }

	override void OnKill(RSLD_Shot s, RSLD_Hit h)
	{
		let t = h.target;
		if (!t || !s.mo || Count(s.pn, s.hand, false) >= MAXSHARDS) return;
		let sh = RSLD3_Shard(Actor.Spawn("RSLD3_Shard", t.pos + (0, 0, t.height * 0.6)));
		if (!sh) return;
		sh.fx = self; sh.mo = s.mo; sh.pn = s.pn; sh.hand = s.hand; sh.mode = RSLD3_Shard.INCOMING;
		sh.phase = 120.0 * Count(s.pn, s.hand, false);
		shards.Push(sh);
		s.Log(String.Format("a shard leaves %s for the %s hand (%d)", t.GetClassName(), RSLD.HandName(s.hand), Count(s.pn, s.hand, false)));
	}

	override void OnHit(RSLD_Shot s, RSLD_Hit h)
	{
		let t = h.target;
		if (s.b2 || h.killed || !RSLD_NewFx.Foe(t)) return;
		s.b2 = true;	// once a pull
		int n = 0;
		for (int i = 0; i < shards.Size(); i++)
		{
			let sh = shards[i];
			if (!sh || sh.pn != s.pn || sh.hand != s.hand || sh.mode != RSLD3_Shard.ORBIT) continue;
			sh.Launch(t, 3 * n);
			n++;
		}
		if (n)
		{
			s.mo.A_StartSound("Plasma/Fire", CHAN_AUTO, CHANF_OVERLAP, 0.6);
			s.Log(String.Format("%d shard(s) launched at %s", n, t.GetClassName()));
		}
	}
}

// one soul shard: INCOMING (from the body to the hand), ORBIT (around the hand), FLYING (launched at a monster)
class RSLD3_Shard : Actor
{
	const INCOMING = 0;
	const ORBIT = 1;
	const FLYING = 2;
	RSLD_Fx_Harvesting fx;
	PlayerPawn mo;
	int pn, hand, mode, delay, age, retarget;
	double phase;
	Actor prey;

	Default
	{
		+NOINTERACTION
		+NOBLOCKMAP
		+NOGRAVITY
		+FORCEXYBILLBOARD
		+BRIGHT
		RenderStyle "Add";
		Scale 0.18;	// about 10 cm across: a glint at the wrist (0.4 filled the view on the rig with the gun near the eye)
	}

	void Launch(Actor t, int wait) { mode = FLYING; prey = t; delay = wait; age = 0; bINVISIBLE = false; }

	override void Tick()
	{
		if (!mo || mo.health <= 0 || !fx) { Destroy(); return; }
		int k = pn * 2 + hand;
		age++;
		if (mode == INCOMING)
		{
			bool live = fx.AnchorLive(k);
			Vector3 to = live ? fx.anchor[k] : mo.pos + (0, 0, mo.height * 0.6);
			Vector3 d = to - pos;
			double l = d.Length();
			double sp = min(6.0 + age * 0.8, 22.0);
			if (l <= max(sp, 8.0))
			{
				mode = ORBIT;
				mo.A_StartSound("misc/i_pkup", CHAN_AUTO, CHANF_OVERLAP, 0.5);
				if (RSLD.Debug()) Console.Printf("RSLD %d Harvesting: a shard reached the %s hand", level.maptime, RSLD.HandName(hand));
			}
			else SetOrigin(pos + d / l * sp, true);
			if (age & 1) RSLD3_Gfx.P(pos, fx.teal, 3, 8, (0, 0, 0), 0.6);
			if (age > 140) Destroy();
			return;
		}
		if (mode == ORBIT)
		{
			// hidden while another gun is in that hand; around the barrel's axis, 6 units out, a turn every 30 tics
			bINVISIBLE = !fx.AnchorLive(k);
			if (bINVISIBLE) return;
			phase += 12;
			Vector3 ax = fx.axis[k];
			Vector3 u = (ax.y, -ax.x, 0);
			if (u.Length() < 0.01) u = (1, 0, 0);
			u = u.Unit();
			Vector3 v = (ax.y * u.z - ax.z * u.y, ax.z * u.x - ax.x * u.z, ax.x * u.y - ax.y * u.x);	// ax x u
			SetOrigin(fx.anchor[k] + (u * cos(phase) + v * sin(phase)) * 6, true);
			return;
		}
		// FLYING
		if (delay > 0) { delay--; return; }
		if (!prey || prey.health <= 0)
		{
			prey = null;
			if (retarget++ == 0) prey = Nearest();
			if (!prey) { RSLD3_Gfx.Burst(pos, fx.teal, 6, 1.5, 3, 10); Destroy(); return; }
		}
		Vector3 c = prey.pos + (0, 0, prey.height * 0.55);
		Vector3 d = c - pos;
		double l = d.Length();
		if (l <= prey.radius + 6 || age > 90)
		{
			if (l <= prey.radius + 6)
			{
				int hp = prey.health;
				let h = RSLD.H();
				if (h) h.inDamage = true;	// the shard's own blow, not a new shot of the gun
				prey.DamageMobj(self, mo, RSLD_Fx_Harvesting.SHARD_DMG, 'Plasma', DMG_THRUSTLESS);
				if (h) h.inDamage = false;
				RSLD3_Gfx.Burst(c, fx.teal, 10, 3, 3, 10);
				RSLD3_Gfx.P(c, fx.white, 14, 4, (0, 0, 0), 1.0, -2);
				prey.A_StartSound("Sparks/Sound" .. random(1, 4), CHAN_AUTO, CHANF_OVERLAP, 0.7);
				if (RSLD.Debug()) Console.Printf("RSLD %d Harvesting: a shard hit %s for %d (health %d -> %d)", level.maptime, prey ? prey.GetClassName() : 'nothing', RSLD_Fx_Harvesting.SHARD_DMG, hp, prey ? prey.health : 0);
			}
			Destroy();
			return;
		}
		SetOrigin(pos + d / l * min(20.0, l), true);
		RSLD3_Gfx.P(pos, fx.teal, 4, 6, (0, 0, 0), 0.8);
	}

	// the nearest hostile monster within 384 it can see (once, when its own died)
	Actor Nearest()
	{
		Actor best; double bd = 385;
		let it = BlockThingsIterator.Create(self, 384);
		while (it.Next())
		{
			let a = it.thing;
			if (!RSLD_NewFx.Foe(a)) continue;
			double d = Distance3D(a);
			if (d < bd && CheckSight(a, SF_IGNOREVISIBILITY)) { best = a; bd = d; }
		}
		return best;
	}

	States
	{
	Spawn:
		R3SH A -1 Bright;
		Stop;
	}
}
