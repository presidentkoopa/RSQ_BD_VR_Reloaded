// LD mode: BD22 VR's OWN legendary effects (lane L3, 2026-12-07; design and status: NEW_EFFECTS.md next to this file).
// LegenDoom 3.0 has no token for these effects: they are RSLD_Fx_<Name> classes like the LegenDoom ports, registered by
// the handler because RSLD_NewFx.IsNew knows them (handler.zs OnRegister), rolled onto drops and kiosk offers here
// (Maybe), and kept like any legendary in the gun's own record (RSLD_GunBind, l1_legend.zs): each hand fires with its
// gun's record, so no LegenDoom token is needed (the mirror gives LegenDoom the slot's EffectActive and rarity tokens).
// LegenDoom's pickup screen has no page for them, so pickup.zs names them with Announce. Everything here is reached
// only through the LD handler: nothing runs without LegenDoom 3.0.
// Included from ZSCRIPT.rsz (one line), so the handler and these files compile together.

#include "zscript/rsld/new_gfx.zs"
#include "zscript/rsld/new_juggle.zs"
#include "zscript/rsld/new_conduct.zs"
#include "zscript/rsld/new_expose.zs"
#include "zscript/rsld/new_deflect.zs"
#include "zscript/rsld/new_harvest.zs"
#include "zscript/rsld/new_flip.zs"
#include "zscript/rsld/new_dilate.zs"

// the table (a class of its own: on QZD 17.3 a static function cannot read its own class's static array unqualified)
class RSLD3_Data
{
	// name | rarity (0 Common .. 3 Epic, RSLD_Data.Rarities; -1: registered, so the rig probe can force it, but never
	// rolled) | LegenDoom slots it rolls on (RSLD_Data.Slots)
	static const string Table[] =
	{
		"Juggling|1|2,3,4,5,7",
		"Conducting|2|2,5,7",
		"Exposing|2|2,5",
		"Deflecting|3|2,3,4",		// guns only: a fist's swat is RSQ Melee's (WHO_OWNS_WHAT.md, Hands and melee)
		"Dilating|3|5,6,7,8",
		"Harvesting|2|1,3,4,6",
		"Flipping|3|2,3"			// VR only: the free off hand tosses the coin
	};
}

class RSLD_NewFx play
{

	clearscope static bool IsNew(string e)
	{
		if (e == "") return false;
		for (int i = 0; i < RSLD3_Data.Table.Size(); i++)
		{
			string row = RSLD3_Data.Table[i];
			int bar = row.IndexOf("|");
			if (bar > 0 && row.Left(bar) ~== e) return true;
		}
		return false;
	}

	// a living enemy worth a shot. BD22's dying bodies (Dying_Headshot, DyingBaron1 ...) are +ISMONSTER +SHOOTABLE with 9999
	// health and no COUNTKILL while their death plays out: a chain, a shard or a ricochet must not go to a corpse
	static bool Foe(Actor a)
	{
		if (!a || !a.bIsMonster || !a.bSHOOTABLE || a.health <= 0 || a.bFRIENDLY || a.player) return false;
		if (a.bCOUNTKILL || a.bBOSS) return true;
		string cn = a.GetClassName();
		cn = cn.MakeLower();
		return cn.IndexOf("dying") < 0;
	}

	static bool On()
	{
		cvar c = cvar.FindCvar("rsld_new_effects");
		return !c || c.GetBool();
	}

	// a drop's / a kiosk offer's effect: with rsld_new_chance %, one of ours that rolls at rarity r on slot s instead
	static string Maybe(int s, int r, string e)
	{
		if (!On() || s < 0 || s > 8 || r < 0) return e;
		cvar cc = cvar.FindCvar("rsld_new_chance");
		int chance = cc ? clamp(cc.GetInt(), 0, 100) : 25;
		if (random(1, 100) > chance) return e;
		Array<string> pool;
		for (int i = 0; i < RSLD3_Data.Table.Size(); i++)
		{
			Array<string> f; RSLD3_Data.Table[i].Split(f, "|");
			if (f.Size() < 3 || f[1].ToInt() != r) continue;
			Array<string> sl; f[2].Split(sl, ",");
			for (int k = 0; k < sl.Size(); k++) if (sl[k].ToInt() == s) { pool.Push(f[0]); break; }
		}
		if (pool.Size() == 0) return e;
		string pick = pool[random(0, pool.Size() - 1)];
		if (RSLD.Debug()) Console.Printf("RSLD new effect: %s %s %s -> %s (BD22 VR's own, %d%%)", RSLD_Data.Slots[s], RSLD_Data.Rarities[r], e, pick, chance);
		return pick;
	}

	// pickup.zs, for a legendary of ours taken: LegenDoom's pickup screen reads its effect token, which ours have none of
	// (it prints "fuck it broke"); the name and the first line of the description on screen, once per gun and effect
	// (RSLD3_Seen remembers, across maps)
	static void Announce(Actor mo, Name gun, string eff, int rar)
	{
		if (!mo || !mo.player) return;
		let seen = RSLD3_Seen(mo.FindInventory("RSLD3_Seen"));
		if (!seen) { mo.GiveInventory("RSLD3_Seen", 1); seen = RSLD3_Seen(mo.FindInventory("RSLD3_Seen")); }
		if (!seen) return;
		string key = gun .. "|" .. eff;
		if (seen.keys.Find(key) < seen.keys.Size()) return;
		seen.keys.Push(key);
		string col = rar == 3 ? "\cf" : rar == 2 ? "\cn" : rar == 1 ? "\cd" : "\cj";
		mo.A_Print(String.Format("%s%s\n\cj%s", col, Title(eff), Desc(eff)), 4);
		if (RSLD.Debug()) Console.Printf("RSLD new effect: %s on %s (%s)", eff, gun, RSLD_Data.Rarities[clamp(rar, 0, 3)]);
	}

	clearscope static string Title(string eff)
	{
		string k = "LD_FX_TITLE_" .. eff;
		string t = StringTable.Localize("$" .. k);
		if (t == k || t == "") t = eff;
		return t;
	}

	clearscope static string Desc(string eff)
	{
		string k = "LD_FX_DESCR_" .. eff;
		string t = StringTable.Localize("$" .. k);
		if (t == k) return "";
		int nl = t.IndexOf("\n");
		return nl > 0 ? t.Left(nl) : t;
	}
}

// the BD22 VR effects already announced to this player (gun|effect); kept across maps like any inventory
class RSLD3_Seen : Inventory
{
	Array<String> keys;
	Default { Inventory.MaxAmount 1; +INVENTORY.UNDROPPABLE; +INVENTORY.UNTOSSABLE; +INVENTORY.QUIET; +INVENTORY.PERSISTENTPOWER }
}

// the gun's barrel in the world, for the effects that use where the gun really is (VR: the controller to the drawn
// muzzle, RSQ_Muzzle; flat: the view, forward)
class RSLD3_Barrel play
{
	Vector3 base, tip, dir;
	bool vr;

	// the controller only (no muzzle, no trace: cheap enough for every tic): where the hand is and where it points
	static Vector3, Vector3 Hand(PlayerPawn mo, int hand)
	{
		double ps = mo.Level.pixelstretch;
		if (ps <= 0) ps = 1.2;
		if (RSVR_VRHand.InVR(mo))
		{
			if (hand == RSLD.OFF) return RSVR_VRHand.OffPos(mo), RSVR_VRHand.OffDir(mo, 0, 0, ps);
			return RSVR_VRHand.HandPos(mo), RSVR_VRHand.HandDir(mo, 0, 0, ps);
		}
		double cp = cos(mo.pitch);
		Vector3 d = (cp * cos(mo.angle), cp * sin(mo.angle), -sin(mo.pitch));
		return (mo.pos.x, mo.pos.y, mo.player ? mo.player.viewz - 14 : mo.pos.z + 30) + d * 18, d;
	}

	// fills b for this hand; false when the player has no body
	static bool Get(PlayerPawn mo, int hand, RSLD3_Barrel b)
	{
		if (!mo || !mo.player || !b) return false;
		double ps = mo.Level.pixelstretch;
		if (ps <= 0) ps = 1.2;
		b.vr = RSVR_VRHand.InVR(mo);
		if (b.vr)
		{
			bool ok;
			if (hand == RSLD.OFF)
			{
				b.base = RSVR_VRHand.OffPos(mo);
				b.dir = RSVR_VRHand.OffDir(mo, 0, 0, ps);
				[b.tip, ok] = RSQ_Muzzle.OffWhere(mo);
			}
			else
			{
				b.base = RSVR_VRHand.HandPos(mo);
				b.dir = RSVR_VRHand.HandDir(mo, 0, 0, ps);
				[b.tip, ok] = RSQ_Muzzle.Where(mo);
			}
			// no drawn muzzle (fists, the axe, a wall in the way): the hand and a short reach past it
			if (!ok || (b.tip - b.base).Length() < 4) b.tip = b.base + b.dir * 16;
			return true;
		}
		double cp = cos(mo.pitch);
		b.dir = (cp * cos(mo.angle), cp * sin(mo.angle), -sin(mo.pitch));
		b.base = (mo.pos.x, mo.pos.y, mo.player.viewz - 10);
		b.tip = b.base + b.dir * 32;
		return true;
	}
}

// THE HOSTILE PROJECTILES (Deflecting, Dilating). Doom's projectiles are not in the blockmap (the Projectile flag combo
// sets NOBLOCKMAP), so no BlockThingsIterator finds them: they are listed here as they spawn. A monster's missile gets
// its target (its shooter) after its spawn event (P_SpawnMissile), so every MISSILE is listed at its spawn and kept from
// the next tic on only if a monster fired it and it does damage (BD22's gore flies as MISSILE with none); destroyed ones
// and ones a Deflecting gun made the player's leave. Cost: a push per projectile spawned, one pass over the
// short list a tic (only monsters' projectiles in flight stay in it).
// Also the rig probes for these effects (TEST ONLY: never in a menu): netevents rsld3_*; rsld_fx:<Name> forces one.
class RSLD3_Handler : EventHandler
{
	bool ldOn;
	Array<Actor> mis;
	Array<int> misTic;

	override void OnRegister() { ldOn = RSLD.On(); }

	static RSLD3_Handler Get() { return RSLD3_Handler(EventHandler.Find("RSLD3_Handler")); }

	static bool HostileMissile(Actor a)
	{
		if (!a || !a.bMISSILE || a.bNOINTERACTION) return false;
		let o = a.target;
		return o && !o.player && o.bIsMonster && !o.bFRIENDLY;
	}

	override void WorldThingSpawned(WorldEvent e)
	{
		if (!ldOn || !e.Thing || !e.Thing.bMISSILE || e.Thing.player) return;
		mis.Push(e.Thing); misTic.Push(level.maptime);
	}

	override void WorldTick()
	{
		if (!ldOn) return;
		for (int i = mis.Size() - 1; i >= 0; i--)
		{
			let a = mis[i];
			if (a && level.maptime == misTic[i]) continue;
			if (a && misTic[i] >= 0)
			{	// vetted once, the tic after its spawn: a monster's, and it hurts (BD22's flying gore and its monsters' aim-check probes, MonsterTargetCheck, are MISSILE too, with no damage)
				if (HostileMissile(a) && a.GetMissileDamage(0, 1) > 0) { misTic[i] = -1; continue; }
			}
			else if (HostileMissile(a)) continue;
			mis.Delete(i); misTic.Delete(i);
		}
	}

	override void NetworkProcess(ConsoleEvent e)
	{
		if (e.Name.Left(6) != "rsld3_" || !RSLD.On()) return;
		int pn = e.Player;
		if (pn < 0 || pn >= MAXPLAYERS || !playeringame[pn] || !players[pn].mo) return;
		let p = players[pn].mo;
		let b = new("RSLD3_Barrel");
		RSLD3_Barrel.Get(p, RSLD.MAIN, b);
		string n = e.Name;
		if (n == "rsld3_where")
		{
			Console.Printf("RSLD3 probe: player (%.0f %.0f %.0f) vr %d hand (%.1f %.1f %.1f) muzzle (%.1f %.1f %.1f) dir (%.2f %.2f %.2f)",
				p.pos.x, p.pos.y, p.pos.z, b.vr, b.base.x, b.base.y, b.base.z, b.tip.x, b.tip.y, b.tip.z, b.dir.x, b.dir.y, b.dir.z);
			return;
		}
		// a hostile projectile <class> fired from <dist> units ahead of the muzzle straight at it, by the last probe target
		if (n.Left(14) == "rsld3_incoming")
		{
			string cls = n.Mid(15);
			class<Actor> c = cls;
			let h = RSLD.H();
			Actor shooter;
			if (h) for (int i = h.probeTargets.Size() - 1; i >= 0 && !shooter; i--) shooter = h.probeTargets[i];
			if (!c || !shooter) { Console.Printf("RSLD3 probe: no class %s or no probe target", cls); return; }
			double d = e.Args[0] > 0 ? e.Args[0] : 200;
			Vector3 from = b.tip + (b.dir.x, b.dir.y, 0) * d;
			let m = Actor.Spawn(c, from, NO_REPLACE);
			if (!m) return;
			m.target = shooter;
			Vector3 to = b.tip - (0, 0, m.height * 0.5);
			Vector3 v = to - from;
			double l = v.Length();
			if (l > 0) m.vel = v / l * m.speed;
			m.angle = VectorAngle(m.vel.x, m.vel.y);
			Console.Printf("RSLD3 probe: %s fired from (%.0f %.0f %.0f) at the muzzle, speed %.1f, by %s", m.GetClassName(), from.x, from.y, from.z, m.speed, shooter.GetClassName());
			return;
		}
		// the hand pose's height: a gun held at chest height in front of the body for the rig (cm off the default)
		if (n == "rsld3_unbind")	// the held gun's legendary removed (RSLD_Legend.Set with no effect)
		{
			if (p.player.ReadyWeapon) RSLD_Legend.Set(p, p.player.ReadyWeapon.GetClassName(), "", 0);
			Console.Printf("RSLD3 probe: the held gun's legendary removed");
			return;
		}
		if (n.Left(10) == "rsld3_roll")	// what a drop of slot Args[0], rarity Args[1] rolls, Args[2] times
		{
			int s = clamp(e.Args[0], 0, 8), r = clamp(e.Args[1], 0, 3), times = max(1, e.Args[2]);
			int ours = 0;
			string l = "";
			for (int i = 0; i < times; i++) { string x = RSLD_NewFx.Maybe(s, r, "LD"); if (x != "LD") { ours++; if (l.IndexOf(x) < 0) l = l .. " " .. x; } }
			Console.Printf("RSLD3 probe: %d / %d drops of %s %s rolled ours:%s", ours, times, RSLD_Data.Slots[s], RSLD_Data.Rarities[r], l);
			return;
		}
		if (n == "rsld3_watch")	// how many state changes probe target Args[0] makes in the next Args[1] tics
		{
			let h = RSLD.H();
			int ti = e.Args[0];
			if (!h || ti < 0 || ti >= h.probeTargets.Size() || !h.probeTargets[ti]) { Console.Printf("RSLD3 probe: no target %d", ti); return; }
			let w = new("RSLD3_Watch");
			w.a = h.probeTargets[ti]; w.left = max(1, e.Args[1]); w.total = w.left; w.st = w.a.CurState; w.x0 = w.a.pos.xy;
			return;
		}
		if (n.Left(10) == "rsld3_drop")	// a legendary pickup of the held gun (slot Args[0], rarity Args[1], effect <name>) touched by the player, as a drop is
		{
			string eff = n.Mid(11);
			let tp = RSLD_LegendaryPickup(Actor.Spawn("RSLD_LegendaryPickup", p.pos));
			if (!tp) return;
			Name g = p.player.ReadyWeapon ? RSLD_Data.BaseGun(p.player.ReadyWeapon.GetClassName()) : 'None';
			tp.Setup(clamp(e.Args[0], 0, 8), clamp(e.Args[1], 0, 3), eff, true, g);
			bool ok; Actor dummy;
			[ok, dummy] = tp.CallTryPickup(p);
			Console.Printf("RSLD3 probe: a legendary %s pickup (%s %s) %s", eff, RSLD_Data.Slots[clamp(e.Args[0], 0, 8)], RSLD_Data.Rarities[clamp(e.Args[1], 0, 3)], ok ? "taken" : "left lying");
			if (!ok && tp) tp.Destroy();
			return;
		}
		if (n == "rsld3_gfx")	// the particle textures found, and a test pattern in front of the gun (left: textured, right: plain)
		{
			string l = "";
			static const string tn[] = { "R3PCA0", "R3SHA0", "R3PGA0", "R3PVA0", "R3PWA0", "R3WSA0", "R3CNA0" };
			for (int i = 0; i < 7; i++) { TextureID t = RSLD3_Gfx.Tex(tn[i]); l = l .. String.Format(" %s %s", tn[i], t.IsValid() ? "ok" : "MISSING"); }
			Console.Printf("RSLD3 probe: textures:%s", l);
			Vector3 at = b.tip + b.dir * 64;
			RSLD3_Gfx.Bolt(at + (0, 24, 20), at + (0, 24, -20), RSLD3_Gfx.Tex("R3PCA0"), 6, 70);
			RSLD3_Gfx.Line(at + (0, -24, 20), at + (0, -24, -20), RSLD3_Gfx.Tex("R3SHA0"), 4, 70, 4);
			RSLD3_Gfx.Ring(at, 16, RSLD3_Gfx.Tex("R3PVA0"), 16, 5, 70, 90, 0);
			p.A_SpawnParticle(0xFF00FF, SPF_FULLBRIGHT, 70, 6, 0, 64, -40, 40);
			return;
		}
		// a Flipping coin hanging still Args[0] units out along the barrel, Args[1] up, for Args[2] tics (default 60)
		if (n == "rsld3_coin")
		{
			let fl = RSLD_Fx_Flipping(RSLD.H() ? RSLD.H().FindFx("Flipping") : null);
			if (!fl) return;
			Vector3 at = b.tip + b.dir * max(16, e.Args[0]) + (0, 0, e.Args[1]);
			let cn = fl.ProbeCoin(p, at, e.Args[2] > 0 ? e.Args[2] : 60);
			if (cn) Console.Printf("RSLD3 probe: a coin hangs at (%.0f %.0f %.0f)", cn.pos.x, cn.pos.y, cn.pos.z);
			return;
		}
		// a hostile still probe target <class> Args[0] ahead of the player and Args[1] to his left, health Args[2]
		if (n.Left(10) == "rsld3_side")
		{
			let h = RSLD.H();
			class<Actor> c = n.Mid(11);
			if (!h || !c) { Console.Printf("RSLD3 probe: no class %s", n.Mid(11)); return; }
			Vector3 at = p.Vec3Offset(cos(p.angle) * e.Args[0] - sin(p.angle) * e.Args[1], sin(p.angle) * e.Args[0] + cos(p.angle) * e.Args[1], 0);
			let m = Actor.Spawn(c, at, NO_REPLACE);
			if (!m) return;
			m.angle = m.AngleTo(p); m.speed = 0; m.vel = (0, 0, 0);
			if (e.Args[2] > 0) m.health = e.Args[2];
			let hold = new("RSLD_ProbeHold"); hold.m = m;
			h.probeTargets.Push(m);
			Console.Printf("RSLD3 probe: target %s at (%.0f %.0f), %.0f from the player", m.GetClassName(), m.pos.x, m.pos.y, m.Distance2D(p));
			return;
		}
		// the Harvesting shards: each one's hand, state and place
		if (n == "rsld3_shards")
		{
			let hv = RSLD_Fx_Harvesting(RSLD.H() ? RSLD.H().FindFx("Harvesting") : null);
			if (!hv) return;
			int k = 0;
			for (int i = 0; i < hv.shards.Size(); i++) if (hv.shards[i])
			{
				let sh = hv.shards[i];
				Console.Printf("RSLD3 probe: shard %d, %s hand, %s, at (%.0f %.0f %.0f), %.1f from the hand", i, RSLD.HandName(sh.hand), sh.mode == 0 ? "incoming" : sh.mode == 1 ? "orbiting" : "flying",
					sh.pos.x, sh.pos.y, sh.pos.z, (sh.pos - hv.anchor[sh.pn * 2 + sh.hand]).Length());
				k++;
			}
			Console.Printf("RSLD3 probe: %d shard(s)", k);
			return;
		}
		if (n == "rsld3_offhand")	// the off hand: what it holds, where it is beside the gun hand
		{
			let ow = p.player.OffhandWeapon;
			Vector3 o = RSVR_VRHand.OffPos(p), g = RSVR_VRHand.HandPos(p);
			Console.Printf("RSLD3 probe: off hand holds %s (free %d), at (%.1f %.1f %.1f), %.1f from the gun hand (%.1f %.1f %.1f)", ow ? ow.GetClassName() : 'nothing',
				RSLD_Fx_Flipping.OffFree(p), o.x, o.y, o.z, (o - g).Length(), g.x, g.y, g.z);
			return;
		}
		if (n == "rsld3_misspeed")	// the monsters' projectiles in flight: speed now
		{
			for (int i = 0; i < mis.Size(); i++) if (mis[i])
				Console.Printf("RSLD3 probe: projectile %s at (%.0f %.0f %.0f) moving %.1f a tic (speed %.1f), %s", mis[i].GetClassName(), mis[i].pos.x, mis[i].pos.y, mis[i].pos.z, mis[i].vel.Length(), mis[i].speed, HostileMissile(mis[i]) ? "hostile" : "not hostile");
			Console.Printf("RSLD3 probe: %d projectile(s) listed", mis.Size());
			return;
		}
		if (n == "rsld3_tpos")	// every live probe target: where it is, its speed, its health and state
		{
			let h = RSLD.H();
			if (!h) return;
			for (int i = 0; i < h.probeTargets.Size(); i++)
			{
				let m = h.probeTargets[i];
				if (!m) continue;
				Console.Printf("RSLD3 probe: target %d %s at (%.0f %.0f %.0f) %.0f from the player, vel (%.1f %.1f %.1f), health %d, tics %d",
					i, m.GetClassName(), m.pos.x, m.pos.y, m.pos.z, m.Distance2D(p), m.vel.x, m.vel.y, m.vel.z, m.health, m.tics);
			}
			return;
		}
		let ex = RSLD_Fx_Exposing(RSLD.H() ? RSLD.H().FindFx("Exposing") : null);
		if (n == "rsld3_spotat" && ex) { ex.ProbeSpotAtLast(); return; }
	}
}

// rig probe (rsld3_watch): a monster's state changes over some tics (Dilating: about a third inside a bubble)
class RSLD3_Watch : Thinker
{
	Actor a;
	State st;
	int left, total, changes;
	Vector2 x0;
	override void Tick()
	{
		if (!a) { Destroy(); return; }
		if (a.CurState != st) { changes++; st = a.CurState; }
		if (--left > 0) return;
		Console.Printf("RSLD3 probe: %s made %d state change(s) in %d tics and moved %.0f units", a.GetClassName(), changes, total, (a.pos.xy - x0).Length());
		Destroy();
	}
}
