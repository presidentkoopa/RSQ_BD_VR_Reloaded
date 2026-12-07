// LD mode: EVERY GUN ITS OWN LEGENDARY -- the public calls (lane L1, owner 2026-12-07: "every gun can carry a legendoom
// effect, no shared bullshit like now").
//
// WHERE A LEGENDARY LIVES. One record per gun in RSLD_GunBind (pickup.zs), an inventory item on the player, so it is saved
// with the game. A record is keyed by the gun as RSLD_Data.BaseGun names it: its Purist / Dual copies and its off-hand copy
// RSQ_Off_<Gun> are the same gun and share it; any two different guns never do, even in the same LegenDoom slot. A record
// holds: the gun, its LegenDoom slot (0 Fists .. 8 BFG9000, RSLD_Data.Slots), rarity (0 Common .. 3 Epic, -1 unknown),
// effect (LegenDoom's name, e.g. "Vampiric"), and Upgrading's level and meter.
// LegenDoom's own per-slot tokens (LD<Slot>EffectActive / Legendary<Rarity> / Effect_<Name> / UpgradeLevel / UpgradeMeter)
// are only a MIRROR of the guns in hand (RSLD_Handler.SyncLegends: main hand first, then the off hand), so LegenDoom's
// info and pickup screens, its token readers and RSQ Wheel see the gun you hold. Never write those tokens yourself: call
// Set, which writes the record and the mirror. Tokens LegenDoom gives on its own (its Start Options) are moved onto a gun
// of that slot within 17 tics (RSLD_Handler.Migrate).
//
// THE CALLS (play scope unless marked; p a PlayerPawn, w a Weapon the player carries, hand RSLD.MAIN / RSLD.OFF):
//   RSLD_Legend.Of(w)                   -> effect, rarity, level   the gun's own legendary ("" , -1, 0 when it has none)
//                                                                  (clearscope: UI may call it too)
//   RSLD_Legend.Hand(p, hand)           -> effect, rarity, Weapon   what that hand fires with now: its gun's own legendary,
//                                                                  "" when none or when rsld_offhand_legendary is off for
//                                                                  the off hand (the off hand's free fist is the fists gun)
//   RSLD_Legend.OfGun(p, gunClass)      -> effect, rarity, level   by class name (any copy of the gun); the player need not
//                                                                  carry it (a record outlives a lost gun)
//   RSLD_Legend.Set(p, gunClass, eff, rarity)   gives that gun this legendary (replacing its own), mirrored into
//                                                                  LegenDoom's slot now; eff "" removes the gun's legendary.
//                                                                  false for a class that is not one of BD22 VR's guns
//   RSLD_Legend.Slot(gunClass)          -> LegenDoom slot 0..8 of a BD22 / BD22 VR gun, -1 for anything else (clearscope)
//   RSLD_Legend.Guns(p, out names)      -> every gun of the player's that has a legendary (class names, the guns' own)
//   RSLD_Legend.Give(p, slot, rarity, eff, gunClass, replace)  the real legendary pickup made at the player and taken as
//                                                                  touching it would (LegenDoom's pickup screen, jingle; the
//                                                                  gun handed over if he lacks it). replace false: a gun that
//                                                                  has a legendary already leaves it lying (returns 2);
//                                                                  true: it replaces that gun's. 1 taken, 0 not made.
// Without LegenDoom loaded every call answers "none" and changes nothing.
class RSLD_Legend play
{
	clearscope static string, int, int Of(Weapon w)
	{
		int rar, lvl;
		string e = RSLD_GunBind.EffOf(w, rar, lvl);
		return e, rar, lvl;
	}

	static string, int, Weapon Hand(PlayerPawn p, int hand)
	{
		if (!p || !p.player || !RSLD.On()) return "", -1, null;
		let w = RSLD_Handler.HandWeapon(p, hand);
		if (!w || (hand == RSLD.OFF && !RSLD_Handler.OffOn())) return "", -1, w;
		int rar, lvl;
		string e = RSLD_GunBind.EffOf(w, rar, lvl);
		return e, e == "" ? -1 : rar, w;
	}

	static string, int, int OfGun(PlayerPawn p, string gunClass)
	{
		let b = RSLD_GunBind.Get(p);
		int i = b ? b.Find(gunClass) : -1;
		if (i < 0) return "", -1, 0;
		return b.lgEff[i], b.lgRar[i], b.lgLvl[i];
	}

	clearscope static int Slot(string gunClass)
	{
		string cn = gunClass;
		if (cn.Left(8) == "RSQ_Off_") cn = cn.Mid(8);
		for (int i = 0; i < RSLD_Data.Family.Size(); i++)
		{
			string f = RSLD_Data.Family[i];
			int bar = f.IndexOf("|");
			if (f.Mid(bar + 1) ~== cn) return f.Left(bar).ToInt();
		}
		return -1;
	}

	static bool Set(PlayerPawn p, string gunClass, string eff, int rarity)
	{
		let h = RSLD.H();
		int s = Slot(gunClass);
		if (!h || !p || s < 0 || !RSLD.On()) return false;
		h.SetGunLegendary(p, RSLD_Data.BaseGun(gunClass), s, eff, clamp(rarity, -1, 3));
		return true;
	}

	static int Guns(PlayerPawn p, out Array<String> names)
	{
		names.Clear();
		let b = RSLD_GunBind.Get(p);
		for (int i = 0; b && i < b.lgGun.Size(); i++) names.Push(b.lgGun[i]);
		return names.Size();
	}

	static int Give(PlayerPawn p, int slot, int rarity, string eff, string gunClass, bool replace)
	{
		if (!RSLD.On() || !p || !p.player || slot < 0 || slot > 8) return 0;
		let lp = RSLD_LegendaryPickup(Actor.Spawn("RSLD_LegendaryPickup", p.pos + (0, 0, 8)));
		if (!lp) return 0;
		lp.angle = p.angle;
		lp.replace = replace;
		lp.Setup(slot, rarity, eff, true, gunClass == "" ? 'None' : Name(gunClass));
		bool ok; Actor dummy;
		[ok, dummy] = lp.CallTryPickup(p);
		if (ok) return 1;
		if (lp && !lp.bDestroyed) { lp.pickupDelay = 35; lp.bSPECIAL = false; }
		return 2;
	}
}
