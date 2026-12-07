// Lane L2 (2026-12-07): effect-side reads of a gun's OWN legendary (lane L1's per-gun storage, l1_legend.zs).
// LegenDoom's slot tokens (LD<Slot>Effect_<Name>, LD<Slot>UpgradeLevel / UpgradeMeter) only mirror the gun in LegenDoom's
// place of that slot (main hand first: RSLD_Handler.SyncLegends). When both hands hold different guns of one slot, the off
// hand's gun is not mirrored, so an effect that read the tokens gave it the main hand's values. These calls read the
// firing gun's own record instead, and the mirror only when that gun IS the one mirrored (the tokens are then the live
// copy: ld_g8_rules.zs raises the Upgrading meter there, RSLD_Handler.Capture writes it back on a swap).
class RSLD_L2 play
{
	// BD22's VR axe / Dragonslayer blade hit (rsvr/melee.zs Strike: AxeAttack, AxeAttackNoDecal, DSAttack, DSAttack2)
	static bool Blade(Actor a)
	{
		if (!a) return false;
		string n = a.GetClassName();
		return n.IndexOf("AxeAttack") >= 0 || n.Left(8) == "DSAttack";
	}

	// is gun w the one mirrored in LegenDoom's place of its slot (its tokens are live)
	static bool Mirrored(PlayerPawn p, Weapon w, out int slot)
	{
		slot = w ? RSLD_Legend.Slot(w.GetClassName()) : -1;
		let b = RSLD_GunBind.Get(p);
		if (!b || slot < 0) return false;
		return b.gun[slot] != 'None' && RSLD_Data.SameGun(w.GetClassName(), b.gun[slot]);
	}

	// the effect gun w fires with (its own legendary; "" none)
	static string Eff(Weapon w)
	{
		string e; int r, l;
		[e, r, l] = RSLD_Legend.Of(w);
		return e;
	}

	// Upgrading's level of gun w: the slot's live token when w is mirrored, else its record
	static int UpLevel(PlayerPawn p, Weapon w)
	{
		if (!p || !w) return 0;
		int s;
		if (Mirrored(p, w, s)) return RSLD.Has(p, "LD" .. RSLD_Data.Slots[s] .. "UpgradeLevel");
		string e; int r, l;
		[e, r, l] = RSLD_Legend.Of(w);
		return l;
	}

	// LegenDoom's meter (LEGNDLIB.acs:217 LD_UpgradingUpgrader) feeds EVERY owned weapon with Upgrading below its max level
	// (LD_HasEffect over all its weapons). Per gun now: the guns mirrored take it in their slot tokens (the caller does
	// that, as before); every other carried gun with Upgrading takes it in its own record. Returns how many took points.
	static int FeedRecords(PlayerPawn p, int pts, string what)
	{
		let b = RSLD_GunBind.Get(p);
		if (!b || pts <= 0) return 0;
		int fed = 0;
		for (int i = 0; i < b.lgGun.Size(); i++)
		{
			if (!(b.lgEff[i] ~== "Upgrading") || i >= b.lgLvl.Size() || i >= b.lgMtr.Size()) continue;
			int s = b.lgSlot[i];
			if (s < 0 || s > 8 || b.gun[s] == b.lgGun[i]) continue;	// mirrored: the tokens take it
			if (!RSLD_GunBind.OwnsGun(p, b.lgGun[i])) continue;			// LegenDoom counts the weapons owned
			class<Inventory> lv = "LD" .. RSLD_Data.Slots[s] .. "UpgradeLevel";
			class<Inventory> mt = "LD" .. RSLD_Data.Slots[s] .. "UpgradeMeter";
			if (!lv || !mt) continue;
			int lvMax = GetDefaultByType(lv).MaxAmount, mtMax = GetDefaultByType(mt).MaxAmount;
			if (b.lgLvl[i] >= lvMax) continue;
			fed++;
			int m0 = b.lgMtr[i];
			b.lgMtr[i] += pts;
			if (b.lgMtr[i] >= mtMax) { b.lgMtr[i] = 0; b.lgLvl[i]++; }
			if (RSLD.Debug())
				Console.Printf("RSLD %d Upgrading pickup: %s: +%d -> %s (not in hand's slot place) meter %d -> %d/%d level %d", level.maptime, what, pts, b.lgGun[i], m0, b.lgMtr[i], mtMax, b.lgLvl[i]);
		}
		return fed;
	}
}
