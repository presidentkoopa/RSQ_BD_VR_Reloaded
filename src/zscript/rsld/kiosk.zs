// 2.0.4y: THE BOSS KIOSK'S LEGENDARIES (RSQ UBQ Series design/KIOSK.md, owner 2026-11-16 04:47-04:52).
// A Boss win in the RSQ UBQ Series (RSQ Miniboss) can drop a kiosk in place of the Boss's one legendary weapon. The kiosk
// offers legendaries rolled HERE, the way the Boss's single drop is rolled (RSLD_Reroll.TierRarity at the fight's tier, an
// effect LegenDoom rolls at that rarity on that slot that the LD mode carries: RSLD_Reroll.PickAt), and a bought one is
// made HERE as the real legendary (RSLD_LegendaryPickup, the same pickup the Boss drops). Asked by name, nothing links:
//
//   ServiceIterator.Find("RSLD_KioskService") -> the class name checked
//   GetInt("ready")                          1 when the LD mode is on (LegenDoom 3.0 loaded), else 0
//   GetString("roll", "", n, tier)           n offers (1..6) at a Boss of that tier (1 = the first tier, as RSLD_Handler
//                                            counts it: RSQ Miniboss's tier + 1), on n different slots (melee left out):
//                                            "slot|rarity|effect;slot|rarity|effect;..." ("" none). rarity 0 Common ..
//                                            3 Epic (RSLD_Data.Rarities), effect a LegenDoom effect name
//   GetString("roll.kiosk", "", n, tier)     2.0.5w: the same for a Boss kiosk: Common .. Rare only, odds climbing with the tier
//   GetString("raise", "<offer>")            the offer one rarity step up, with an effect LegenDoom rolls at the new
//                                            rarity on that slot (the same one when it rolls there too); "" at Epic or none
//   GetString("gun", "<offer>")              the gun's name (LegenDoom's LD_WEP_NAME_<Slot>), upper case
//   GetString("rarity", "<offer>")           COMMON / UNCOMMON / RARE / EPIC
//   GetString("effect", "<offer>")           the effect's title (LegenDoom's LD_FX_TITLE_<Effect>), upper case
//   GetString("desc", "<offer>")             the first line of its description (LD_FX_DESCR_<Effect>, colour codes out)
//   GetString("class", "<offer>")            the BD22 VR gun the pickup shows and hands over (its class name)
//   GetString("yours", "<offer>", 0, 0, player)  what the player holds on that slot, for the compare card:
//                                            "<rarity>|<effect title>|<owns the gun 0/1>" (rarity -1 and "" when he has no
//                                            legendary on that slot). 2.0.5f (owner 2026-11-22 "Yes, count the family"):
//                                            owns counts the gun's family (RSLD_Data.Family: the starting Rifle for the
//                                            Chaingun, the Silvergun for the Pistol, the Purist / Dual copies)
//   GetString("stats", "<offer>")            2.0.5f (owner 2026-11-22 "Yes, add numbers"): the offer's effect's numbers, as
//                                            this mod's own effect class applies them (Stats below): "label|unit|value|up"
//                                            joined by ";", unit x (a multiplier, 1 = the plain gun) or % (a chance, 0 =
//                                            the plain gun), up 1 when more is better, 0 when less is; "" for an effect that
//                                            is a behaviour with no number (its "desc" says what it does)
//   GetString("yours.stats", "<offer>", 0, 0, player)  the same for the effect the player holds on that offer's slot
//                                            ("" for none, or one with no number)
//   GetString("yours.desc", "<offer>", 0, 0, player)   the first line of that effect's description ("" for none)
//   GetInt("give", "<offer>", 0, 0, player)  makes the real legendary pickup at the player and hands it over: 1 taken,
//                                            2 left lying there (he already carries a legendary of that slot: LegenDoom's
//                                            one per slot; it stays for later), 0 could not be made
//   GetInt("kiosk.take", "", 0, 0, boss)     RSQ Miniboss: this Boss's death drops a kiosk, so its one legendary weapon
//                                            drop (RSLD_Converter, the miniboss's) is not made, nor any other drop the
//                                            converter gives to that death, for 105 tics within 256 units of where it
//                                            died. Only this call suppresses anything;
//                                            without it every drop is as before.
// rsld_debug 1 logs every roll, raise, give and suppressed drop ("RSLD kiosk: ...").
//
// EVERY BRUTAL DOOM WEAPON TYPE, ONE WEAPON A KIOSK (owner 2026-12-07: "ensure the kiosk is capable of offering all
// brutaldoom weapon types. one weapon per kiosk."). Before, an offer named only one of LegenDoom's nine SLOTS
// ("slot|rarity|effect"): the kiosk showed the slot's one stand-in gun (RSLD_Data.Give, so only 8 of BD22's 30 guns could
// ever be shown, the melee slot never), and the gun handed over was a random other gun of that slot (Setup's PickDropGun),
// not the one shown. An offer may now name its GUN as a fourth field, "slot|rarity|effect|gun" (RSLD_KioskGuns below:
// every BD22 / BD22 VR weapon type, off-hand / Purist / Dual copies read as their gun); every request below reads it,
// and a 3-field offer works as before. New requests:
//   GetInt("guns.v")                         1: this kiosk service knows guns (RSQ Miniboss asks before "guns")
//   GetString("guns", "", 0, 0, player)      the weapon types the player carries, "Gun|Gun|..." (RSLD_KioskGuns order)
//   GetString("types")                       every weapon type a kiosk can offer in this load order, "Gun|Gun|..."
//   GetString("roll.gun", "<gun>", n, tier)  n offers (1..6) ON THAT ONE GUN, each a different effect, a Boss kiosk's
//                                            rarity (KioskRarity: Common .. Rare); "" when the LD mode carries none there
//   GetString("roll.gun.epic", "<gun>", n)   the same, every one Epic (a Big Boss's kiosk); fewer when fewer exist
// "give" on a gun offer hands over THAT gun (unless he carries it or a copy) with the offer's effect bound to it; a
// legendary that gun already holds is replaced (the strip's SWAP EFFECT): he chose it at the kiosk and paid for it.
class RSLD_KioskService : Service
{
	// LEGENDARY ECONOMY (2.0.5w, CVARINFO.rsld rsq_ld_economy): on unless switched off
	clearscope static bool Economy() { let c = CVar.FindCVar("rsq_ld_economy"); return !c || c.GetBool(); }
	static play int SlotOf(string offer, out int r, out string e)
	{
		Array<string> f; offer.Split(f, "|");
		r = -1; e = "";
		if (f.Size() < 3) return -1;
		int s = f[0].ToInt();
		r = f[1].ToInt();
		e = f[2];
		if (s < 0 || s > 8 || r < 0 || r > 3) return -1;
		return s;
	}

	// A BOSS KIOSK'S RARITY (2.0.5w; owner 2026-11-25: "kiosk odds climb with color", and orange only from the Big Boss): Common
	// .. Rare, never Epic, the odds moving evenly from 60 / 30 / 10 at the first colour to 5 / 25 / 70 at Red (tier 10, the
	// world's top) and staying there. tier as RSLD_Handler counts it (RSQ Miniboss's tier + 1).
	static int KioskRarity(int tier)
	{
		double k = clamp((tier - 2) / 9.0, 0.0, 1.0);
		double w0 = 60 + (5 - 60) * k, w1 = 30 + (25 - 30) * k, w2 = 10 + (70 - 10) * k;
		double x = frandom(0, w0 + w1 + w2);
		if (x < w0) return 0;
		if (x < w0 + w1) return 1;
		return 2;
	}

	static play string Roll(int n, int tier, bool kiosk = false)
	{
		if (!RSLD.On()) return "";
		n = clamp(n, 1, 6);
		Array<int> slots;
		for (int s = 1; s <= 8; s++) slots.Push(s);	// every gun's slot; melee (LDFists) is not sold
		string res = "";
		int made = 0;
		while (made < n && slots.Size() > 0)
		{
			int k = random(0, slots.Size() - 1);
			int s = slots[k];
			slots.Delete(k);
			int r = kiosk ? KioskRarity(tier) : RSLD_Reroll.TierRarity(tier, true);
			string e = RSLD_Reroll.PickAt(s, r);
			// nothing the LD mode carries at that rarity on that slot: the nearest rarity below, then above, that has one
			for (int d = 1; e == "" && d < 4; d++)
			{
				if (r - d >= 0) { e = RSLD_Reroll.PickAt(s, r - d); if (e != "") { r -= d; break; } }
				if (r + d <= (kiosk ? 2 : 3)) { e = RSLD_Reroll.PickAt(s, r + d); if (e != "") { r += d; break; } }
			}
			if (e == "") continue;
			res = res .. (made ? ";" : "") .. String.Format("%d|%d|%s", s, r, e);
			made++;
		}
		if (RSLD.Debug()) Console.Printf("RSLD kiosk: rolled %d offer(s) at tier %d: %s", made, tier, res);
		return res;
	}

	// the gun an offer names (its fourth field, RSLD_KioskGuns), "" for a slot-only offer
	static string GunOf(string offer)
	{
		Array<string> f; offer.Split(f, "|");
		return f.Size() >= 4 ? f[3] : "";
	}
	// the offer's fourth field again, for an offer made from it ("" for a slot-only one)
	static string GunTail(string offer) { string g = GunOf(offer); return g != "" ? "|" .. g : ""; }

	// N OFFERS ON ONE GUN (owner 2026-12-07, "one weapon per kiosk"): each its own rarity (a Boss kiosk's KioskRarity, or
	// Epic), each a DIFFERENT effect LegenDoom rolls at that rarity on the gun's slot that the LD mode carries; an offer
	// whose rarity has no effect left takes the nearest rarity below, then above, that has one (never past Rare for a
	// Boss kiosk, never under Epic for a Big Boss's). Fewer offers when the slot runs out of effects; "" when none.
	static play string RollGun(string gun, int n, int tier, bool epic)
	{
		if (!RSLD.On()) return "";
		int ti = RSLD_KioskGuns.TypeIndex(gun);
		if (ti < 0) return "";
		int s = RSLD_KioskGuns.SlotOfType(ti);
		string gn = RSLD_KioskGuns.TypeName(ti);
		n = clamp(n, 1, 6);
		Array<string> used;
		string res = "";
		int made = 0;
		for (int k = 0; k < n; k++)
		{
			int r = epic ? 3 : KioskRarity(tier);
			string e = RSLD_KioskGuns.PickNew(s, r, used);
			for (int d = 1; e == "" && d < 4 && !epic; d++)
			{
				if (r - d >= 0) { e = RSLD_KioskGuns.PickNew(s, r - d, used); if (e != "") { r -= d; break; } }
				if (r + d <= 2) { e = RSLD_KioskGuns.PickNew(s, r + d, used); if (e != "") { r += d; break; } }
			}
			if (e == "") break;
			used.Push(e);
			res = res .. (made ? ";" : "") .. String.Format("%d|%d|%s|%s", s, r, e, gn);
			made++;
		}
		if (RSLD.Debug()) Console.Printf("RSLD kiosk: rolled %d offer(s) on the %s at tier %d%s: %s", made, gn, tier, epic ? " (Epic)" : "", res);
		return res;
	}

	static play string Raise(string offer)
	{
		int r; string e;
		int s = SlotOf(offer, r, e);
		if (s < 0 || r >= 3) return "";
		int nr = r + 1;
		// the same effect when LegenDoom rolls it at the new rarity on this slot, else one it does
		bool keeps = false;
		string key = RSLD_Data.Slots[s] .. "|" .. RSLD_Data.Rarities[nr] .. "|" .. e;
		for (int i = 0; i < RSLD_Tables.Rolls.Size() && !keeps; i++) if (RSLD_Tables.Rolls[i] ~== key) keeps = true;
		string ne = keeps ? e : RSLD_Reroll.PickAt(s, nr);
		if (ne == "") return "";
		string res = String.Format("%d|%d|%s", s, nr, ne) .. GunTail(offer);	// a gun offer stays on its gun
		if (RSLD.Debug()) Console.Printf("RSLD kiosk: raised %s -> %s", offer, res);
		return res;
	}

	static play string Clean(string t)
	{
		// LegenDoom's descriptions carry \c colour codes (the escape byte 28 and one letter, or [name]) and line breaks
		string o = "";
		int i = 0, l = t.Length();
		while (i < l)
		{
			int c = t.ByteAt(i);
			if (c == 28)
			{
				i++;
				if (i < l && t.ByteAt(i) == 91) { while (i < l && t.ByteAt(i) != 93) i++; }
				i++;
				continue;
			}
			if (c == 10) break;
			o.AppendCharacter(c);
			i++;
		}
		return o;
	}

	static play string Text(string what, string offer)
	{
		int r; string e;
		int s = SlotOf(offer, r, e);
		if (s < 0) return "";
		string sn = RSLD_Data.Slots[s];
		// a gun offer (2026-12-07): that gun's own name and class, not the slot's stand-in
		int ti = RSLD_KioskGuns.TypeIndex(GunOf(offer));
		if (ti >= 0 && what ~== "gun") return RSLD_KioskGuns.Names[ti];
		if (ti >= 0 && what ~== "class") return RSLD_KioskGuns.TypeName(ti);
		if (what ~== "gun") { string g = StringTable.Localize("$LD_WEP_NAME_" .. sn); g = g.MakeUpper(); return g; }
		if (what ~== "rarity") { string rr = RSLD_Data.Rarities[r]; rr = rr.MakeUpper(); return rr; }
		if (what ~== "effect")
		{
			string k = "LD_FX_TITLE_" .. e;
			string t = StringTable.Localize("$" .. k);
			if (t == k || t == "$" .. k || t == "") t = e;
			t = t.MakeUpper();
			return t;
		}
		if (what ~== "desc")
		{
			string k = "LD_FX_DESCR_" .. e;
			string t = StringTable.Localize("$" .. k);
			if (t == k || t == "$" .. k) return "";
			t = Clean(t);
			t = t.MakeUpper();
			return t;
		}
		if (what ~== "class")
		{
			class<Weapon> c = RSLD_Handler.GiveClassFor(s, null);
			if (!c) return "";
			string cn = c.GetClassName();
			return cn;
		}
		return "";
	}

	// the real legendary, made at the player and offered to him the way touching it would
	static play int Give(string offer, Actor who)
	{
		if (!RSLD.On() || !who || !who.player) return 0;
		int r; string e;
		int s = SlotOf(offer, r, e);
		if (s < 0) return 0;
		// A GUN OFFER (2026-12-07): that gun, and a legendary it already holds is replaced (he chose SWAP EFFECT and paid);
		// without this the pickup's one-legendary-per-gun rule would leave the bought one lying at his feet for good
		string gun = GunOf(offer);
		int ti = RSLD_KioskGuns.TypeIndex(gun);
		if (ti >= 0)
		{
			gun = RSLD_KioskGuns.TypeName(ti);
			int hr; string he;
			[hr, he] = RSLD_KioskGuns.GunLegend(who, gun);
			if (he != "" || hr >= 0)
			{
				RSLD_KioskGuns.ForgetGun(who, gun);
				if (RSLD.Debug()) Console.Printf("RSLD kiosk: the %s's %s %s makes way for the one bought", gun, hr >= 0 ? RSLD_Data.Rarities[hr] : "", he);
			}
		}
		let p = RSLD_LegendaryPickup(Actor.Spawn("RSLD_LegendaryPickup", who.pos + (0, 0, 8)));
		if (!p) return 0;
		p.angle = who.angle;
		if (ti >= 0)
		{
			p.Setup(s, r, e, true, gun);	// the gun shown is the gun given
			// Setup turns a BrutalPistol into the Silvergun with "Silvergun Replaces Pistol" (a drop's rule); a kiosk
			// offer for the Pistol he carries is the Pistol, so it is put back
			if (p.gun != Name(gun))
			{
				p.gun = gun;
				p.look = (class<Weapon>)(RSLD.AC(gun));
				if (p.look) { let d = GetDefaultByType(p.look); if (d.SpawnState) { p.sprite = d.SpawnState.sprite; p.frame = d.SpawnState.frame; } p.scale = d.scale; }
			}
		}
		else p.Setup(s, r, e, true);
		bool ok; Actor dummy;
		[ok, dummy] = p.CallTryPickup(who);
		if (RSLD.Debug()) Console.Printf("RSLD kiosk: gave %s %s %s to player %d: %s", RSLD_Data.Slots[s], RSLD_Data.Rarities[r], e,
			who.PlayerNumber(), ok ? "taken" : "left lying (he carries a legendary of that slot)");
		if (ok) return 1;
		// left lying: it waits a moment before it can be touched (not taken straight back when he steps off)
		if (p && !p.bDestroyed) { p.pickupDelay = 35; p.bSPECIAL = false; }
		return 2;
	}

	override int GetInt(String request, String stringArg, int intArg, double doubleArg, Object objectArg, Name nameArg)
	{
		if (request ~== "ready") return RSLD.On() && Economy() ? 1 : 0;	// 2.0.5w: no kiosks with Legendary Economy off
		if (request ~== "guns.v") return 1;	// 2026-12-07: offers on one named gun ("guns", "roll.gun")
		if (request ~== "give") return Give(stringArg, Actor(objectArg));
		if (request ~== "kiosk.take")
		{
			let a = Actor(objectArg);
			let h = RSLD.H();
			if (!a || !h) return 0;
			h.kioskX.Push(a.pos.x); h.kioskY.Push(a.pos.y); h.kioskT.Push(level.maptime);
			if (RSLD.Debug()) Console.Printf("RSLD kiosk: %s's legendary drop is the kiosk's (%.0f %.0f, t%d)", a.GetClassName(), a.pos.x, a.pos.y, level.maptime);
			return 1;
		}
		return -1;
	}
	static play string Yours(string offer, Actor who)
	{
		int r; string e;
		int s = SlotOf(offer, r, e);
		if (s < 0 || !who) return "";
		string sn = RSLD_Data.Slots[s];
		// a gun offer (2026-12-07): what THAT gun holds, and whether he carries it (or an off-hand / Purist / Dual copy)
		int ti = RSLD_KioskGuns.TypeIndex(GunOf(offer));
		if (ti >= 0)
		{
			int gr; string ge;
			[gr, ge] = RSLD_KioskGuns.GunLegend(who, RSLD_KioskGuns.TypeName(ti));
			string gt = "";
			if (ge != "")
			{
				string k3 = "LD_FX_TITLE_" .. ge;
				gt = StringTable.Localize("$" .. k3);
				if (gt == k3 || gt == "$" .. k3 || gt == "") gt = ge;
				gt = gt.MakeUpper();
			}
			return String.Format("%d|%s|%d", ge == "" ? -1 : gr, gt, RSLD_KioskGuns.Carries(who, ti) ? 1 : 0);
		}
		int hr = -1;
		for (int k = 0; k < 4; k++)
		{
			class<Inventory> rc = "LD" .. sn .. "Legendary" .. RSLD_Data.Rarities[k];
			if (rc && who.CountInv(rc) > 0) hr = k;
		}
		string he = RSLD_Reroll.EffectOf(who, s);
		string title = "";
		if (he != "")
		{
			string k2 = "LD_FX_TITLE_" .. he;
			title = StringTable.Localize("$" .. k2);
			if (title == k2 || title == "$" .. k2 || title == "") title = he;
			title = title.MakeUpper();
		}
		class<Weapon> g = RSLD_Handler.GiveClassFor(s, who);
		// 2.0.5f: the gun's family counts (the Rifle for a Chaingun offer, the Silvergun for a Pistol one)
		bool owns = RSLD_Handler.OwnsGun(who, s, g) || RSLD_Handler.OwnsFamily(who, s);
		return String.Format("%d|%s|%d", he == "" ? -1 : hr, title, owns ? 1 : 0);
	}

	// the effect the player holds on an offer's slot ("" none)
	static play string YourEffect(string offer, Actor who)
	{
		int r; string e;
		int s = SlotOf(offer, r, e);
		if (s < 0 || !who) return "";
		int ti = RSLD_KioskGuns.TypeIndex(GunOf(offer));	// a gun offer: that gun's (2026-12-07)
		if (ti >= 0) { int gr; string ge; [gr, ge] = RSLD_KioskGuns.GunLegend(who, RSLD_KioskGuns.TypeName(ti)); return ge; }
		return RSLD_Reroll.EffectOf(who, s);
	}

	// ================================================================ THE NUMBERS (2.0.5f)
	// What an effect does to the gun in numbers, worked out exactly as its class in this mod applies it, from LegenDoom's
	// own numbers (numbers_*.zs, read from LegenDoom 3.0's code). Only effects whose class applies a plain number are here;
	// many apply it only at a moment (Pristine at full health, Raging with Berserk, Lucky on its lucky pulls, Berserker and
	// Trailblazing at their lowest health, WindUp at full wind-up): the number is the effect's, its description says when.
	// Every other effect is a behaviour with no number: "".
	static string Stat(string res, string label, string unit, double v, bool up)
	{
		return res .. (res == "" ? "" : ";") .. String.Format("%s|%s|%.2f|%d", label, unit, v, up ? 1 : 0);
	}
	static play double N(string e, string k) { return RSLD.Num(e, k); }
	static double Ratio(double a, double b) { return b > 0 ? a / b : 0; }

	static play string Stats(string e)
	{
		if (e == "") return "";
		string res = "";
		class<RSLD_Effect> c = "RSLD_Fx_" .. e;
		// RSLD_DamageRatio (Pristine, Raging, Rampaging, Serious, ProStrat, SteadyShot, CQC, Machine): damage x dmg / base
		if (c && (class<RSLD_DamageRatio>)(c) != null && N(e, "base") > 0) res = Stat(res, "DAMAGE", "x", Ratio(N(e, "dmg"), N(e, "base")), true);
		// RSLD_GroupFx (Exorcist ... DemonSlayer): x mult against LegenDoom's monster group of the effect
		if (c && (class<RSLD_GroupFx>)(c) != null && N(e, "mult") > 0) res = Stat(res, "DMG VS GROUP", "x", N(e, "mult"), true);
		// the pistol's mean damage, LegenDoom's 5 x random(1, 3) (Advanced and SixShooter roll against it)
		double mean = N("Base", "pi_dmg") * (1 + N("Base", "rnd_max")) / 2.0;
		if (e ~== "CQC") res = Stat(res, "SPREAD", "x", Ratio(N(e, "spread"), N(e, "spreadbase")), false);
		else if (e ~== "Machine") res = Stat(res, "FIRE RATE", "x", Ratio(RSLD_G5.BaseCycle(), max(1.0, N(e, "shottics"))), true);
		else if (e ~== "Lucky")
		{
			res = Stat(res, "LUCKY SHOT", "%", N(e, "chance") * 100.0 / 256.0, true);
			res = Stat(res, "DAMAGE", "x", Ratio(N(e, "dmg"), N(e, "base") * 3), true);
		}
		else if (e ~== "Berserker") res = Stat(res, "DAMAGE", "x", Ratio(N(e, "top"), N(e, "base")), true);
		else if (e ~== "Hunting" || e ~== "Rapid")
		{
			if (e ~== "Hunting") res = Stat(res, "DAMAGE", "x", Ratio(N(e, "pi_dmg"), N("Base", "pi_dmg")), true);
			res = Stat(res, "FIRE RATE", "x", Ratio(RSLD_G5.BaseCycle(), N(e, "pi_cyc") - N(e, "pi_rf")), true);
		}
		else if (e ~== "Advanced")
		{
			res = Stat(res, "DAMAGE", "x", Ratio((N(e, "dmg_lo") + N(e, "dmg_hi")) / 2.0, mean), true);
			res = Stat(res, "FIRE RATE", "x", Ratio(RSLD_G5.BaseCycle(), N(e, "cyc") + N(e, "loop")), true);
		}
		else if (e ~== "SixShooter")
		{
			res = Stat(res, "DAMAGE", "x", Ratio((N(e, "dmg_lo") + N(e, "dmg_hi")) / 2.0, mean), true);
			res = Stat(res, "FIRE RATE", "x", RSLD_Fx_SixShooter.OWNER_SPEED, true);
		}
		else if (e ~== "Trailblazing")
		{
			double b = N(e, "pre") + N(e, "end") - N(e, "end_rf");
			res = Stat(res, "FIRE RATE", "x", Ratio(b, b - 3), true);
		}
		else if (e ~== "WindUp") res = Stat(res, "FIRE RATE", "x", Ratio(N("Base", "cg_cyc0") + N(e, "c0"), N("Base", "cg_cyc0")), true);
		else if (e ~== "Entrenched")
		{
			res = Stat(res, "DAMAGE", "x", Ratio(N(e, "cg_dmg"), N("Base", "cg_dmg")), true);
			res = Stat(res, "DMG TAKEN", "x", N(e, "resist"), false);
		}
		else if (e ~== "Efficient") res = Stat(res, "AMMO USE", "x", Ratio(N(e, "take"), N(e, "use")), false);
		else if (e ~== "Unlikely" || e ~== "Improbable" || e ~== "Impossible") res = Stat(res, "FREE SHOT", "%", N(e, "chance") * 100.0 / 256.0, true);
		else if (e ~== "NanoCircuit") res = Stat(res, "HP/AP BONUS", "%", N(e, "chance") * 100.0 / 256.0, true);
		return res;
	}

	override String GetString(String request, String stringArg, int intArg, double doubleArg, Object objectArg, Name nameArg)
	{
		if (request ~== "roll") return Roll(intArg, int(doubleArg));
		if (request ~== "roll.kiosk") return Roll(intArg, int(doubleArg), true);	// 2.0.5w: a Boss kiosk's, up to Rare
		// 2026-12-07 (owner: "all brutaldoom weapon types. one weapon per kiosk."): one gun's offers, the guns he carries
		if (request ~== "roll.gun") return RollGun(stringArg, intArg, int(doubleArg), false);
		if (request ~== "roll.gun.epic") return RollGun(stringArg, intArg, int(doubleArg), true);
		if (request ~== "guns") return RSLD_KioskGuns.CarriedList(Actor(objectArg));
		if (request ~== "types") return RSLD_KioskGuns.Offerable();
		if (request ~== "yours") return Yours(stringArg, Actor(objectArg));
		if (request ~== "stats") { int r; string e; return SlotOf(stringArg, r, e) >= 0 ? Stats(e) : ""; }
		if (request ~== "yours.stats") return Stats(YourEffect(stringArg, Actor(objectArg)));
		if (request ~== "yours.desc")
		{
			string ye = YourEffect(stringArg, Actor(objectArg));
			int r; string e;
			int s = SlotOf(stringArg, r, e);
			return (ye != "" && s >= 0) ? Text("desc", String.Format("%d|%d|%s", s, max(r, 0), ye)) : "";
		}
		if (request ~== "raise") return Raise(stringArg);
		return Text(request, stringArg);
	}
}

extend class RSLD_Handler
{
	Array<double> kioskX, kioskY;	// 2.0.4y: Boss deaths whose legendary drop a kiosk takes (RSLD_KioskService "kiosk.take")
	Array<int> kioskT;
	double dropX, dropY;		// the death DropFromBossfight matched last

	// a kiosk took this drop: every drop the converter puts on that Boss's death for the record's 105 tics (rig kq_e2e2:
	// LegenDoom tossed four more from the map origin 50 tics after the Boss died, and the origin rule gave them to the
	// miniboss's record; the kiosk takes the Boss's legendary, so none of them is made)
	bool KioskTook(double x, double y)
	{
		for (int i = kioskT.Size() - 1; i >= 0; i--)
		{
			if (level.maptime - kioskT[i] > 105) { kioskX.Delete(i); kioskY.Delete(i); kioskT.Delete(i); continue; }
			double dx = kioskX[i] - x, dy = kioskY[i] - y;
			if (dx * dx + dy * dy > 256.0 * 256.0) continue;
			return true;
		}
		return false;
	}
}

// ================================================================ EVERY BRUTAL DOOM WEAPON TYPE (owner 2026-12-07)
// "ensure the kiosk is capable of offering all brutaldoom weapon types. one weapon per kiosk." The weapon types a kiosk
// offer can name: every weapon of brutal22test6's KEYCONF setslot 1-9 lines, read as ONE gun with its copies (its Purist,
// its Dual, and BD22 VR's off-hand RSQ_Off_ copy, which TypeIndex strips), plus BD22 VR's own two guns (BrutalRevolver,
// the Silvergun, KEYCONF.rsqmoon; Machinegun, BD21's machine gun, KEYCONF.rsq). Each row's slot is the LegenDoom slot whose
// effects that gun rolls and carries (RSLD_Data.Family, 2.0.5o: "every gun can be legendary").
// LEFT OUT, on purpose: HandGrenades (setslot 0) -- thrown, not held, so no legendary can work on it (RSLD_Data.Family
// leaves it out); and what BD22 calls a weapon but is not one you carry: the human shields (CguyShield ... ZMANShield),
// vehicles and turrets (BikeHUD, TankGun, MechGun, attackhelicopterGun, ArtilleryTankGun, HeavyMachinegunHUD), the
// demon runes (D4BaronHUD, D4RevenantHUD), ExecutionWeapon, LedgeGrab, RepairTool, AmmoDroper, and BD22 VR's off-hand fist
// RSQ_Hands (the off hand's empty hand, not a gun).
class RSLD_KioskGuns play
{
	// "slot|Gun|copy|copy..." -- the gun first (the class handed over and shown), then what counts as carrying it
	static const string Types[] =
	{
		"0|Melee_Attacks",
		"0|BrutalAxe",
		"0|DSweap",
		"1|Chain_Saw",
		"1|Flamethrower2|PuristFlamethrower2",
		"1|FlameCannon|DualFlameCannon|PuristFlameCannon",
		"2|BrutalPistol|DualPistols|PuristPistol",
		"2|BrutalRevolver",
		"2|BrutalSMG|DualSMG|PuristSMG",
		"2|MP40|DualMP40|PuristMP40",
		"3|Shot_Gun|PuristShot_Gun",
		"3|AssaultShotgun|PuristAssaultShotgun",
		"3|Revolver|PuristRevolver",
		"4|SSG|PuristSSG",
		"5|MiniGun|PuristMiniGun",
		"5|Rifle|DualRifles|PuristRifle",
		"5|MG42|PuristMG42",
		"5|Machinegun",
		"5|Sniper|PuristSniper",
		"6|Rocket_Launcher|PuristRocket_Launcher",
		"6|GrenadeLauncher|PuristGrenadeLauncher",
		"6|IncendiaryLauncher|PuristIncendiaryLauncher",
		"6|Devastator|PuristDevastator",
		"7|Plasma_Gun|DualPlasmaRifles|PuristPlasma_Gun",
		"7|RailGun|PuristRailGun",
		"8|BIG_FUCKING_GUN|PuristBIG_FUCKING_GUN",
		"8|BFG10k|PuristBFG10k",
		"8|NukeLauncher|PuristNukeLauncher",
		"8|Unmaker|PuristUnmaker",
		"8|HellishMissileLauncher|PuristHellishMissileLauncher"
	};
	// the name the kiosk's card and strip show, upper case (BD22's guns carry no Tag of their own)
	static const string Names[] =
	{
		"FISTS", "AXE", "DRAGONSLAYER", "CHAINSAW", "FLAMETHROWER", "FLAME CANNON",
		"PISTOL", "SILVERGUN", "SMG", "MP40",
		"SHOTGUN", "ASSAULT SHOTGUN", "REVOLVER", "SUPER SHOTGUN",
		"MINIGUN", "RIFLE", "MG42", "MACHINE GUN", "SNIPER RIFLE",
		"ROCKET LAUNCHER", "GRENADE LAUNCHER", "INCENDIARY LAUNCHER", "DEVASTATOR",
		"PLASMA RIFLE", "RAILGUN",
		"BFG9000", "BFG10K", "NUKE LAUNCHER", "UNMAKER", "HELLISH MISSILE LAUNCHER"
	};

	// the row a class (or a gun's name) is: the gun or any of its copies, an off-hand copy's RSQ_Off_ taken off; -1 none
	static int TypeIndex(string cn)
	{
		if (cn == "") return -1;
		if (cn.Left(8) == "RSQ_Off_") cn = cn.Mid(8);
		for (int i = 0; i < RSLD_KioskGuns.Types.Size(); i++)
		{
			Array<string> f; RSLD_KioskGuns.Types[i].Split(f, "|");
			for (int j = 1; j < f.Size(); j++) if (cn ~== f[j]) return i;
		}
		return -1;
	}
	static int SlotOfType(int ti)
	{
		if (ti < 0 || ti >= RSLD_KioskGuns.Types.Size()) return -1;
		Array<string> f; RSLD_KioskGuns.Types[ti].Split(f, "|");
		return f[0].ToInt();
	}
	static string TypeName(int ti)
	{
		if (ti < 0 || ti >= RSLD_KioskGuns.Types.Size()) return "";
		Array<string> f; RSLD_KioskGuns.Types[ti].Split(f, "|");
		return f[1];
	}
	// does he carry the gun of row ti, or one of its copies (an off-hand one too)?
	static bool Carries(Actor who, int ti)
	{
		if (!who || ti < 0 || ti >= RSLD_KioskGuns.Types.Size()) return false;
		Array<string> f; RSLD_KioskGuns.Types[ti].Split(f, "|");
		for (let it = who.Inv; it; it = it.Inv)
		{
			if (!Weapon(it)) continue;
			string cn = it.GetClassName();
			if (cn.Left(8) == "RSQ_Off_") cn = cn.Mid(8);
			for (int j = 1; j < f.Size(); j++) if (cn ~== f[j]) return true;
		}
		return false;
	}
	// the weapon types he carries, in the rows' order, "Gun|Gun|..." (owner 2026-11-22: the kiosk offers only guns you have)
	static string CarriedList(Actor who)
	{
		if (!who) return "";
		Array<bool> has;
		for (int i = 0; i < RSLD_KioskGuns.Types.Size(); i++) has.Push(false);
		for (let it = who.Inv; it; it = it.Inv)
		{
			if (!Weapon(it)) continue;
			int ti = TypeIndex(it.GetClassName());
			if (ti >= 0) has[ti] = true;
		}
		string res = "";
		for (int i = 0; i < has.Size(); i++) if (has[i]) res = res .. (res == "" ? "" : "|") .. TypeName(i);
		return res;
	}
	// every type a kiosk can offer in this load order: its class is loaded and its slot has an effect the LD mode carries
	static string Offerable()
	{
		string res = "";
		Array<string> none;
		for (int i = 0; i < RSLD_KioskGuns.Types.Size(); i++)
		{
			if (!RSLD.AC(TypeName(i))) continue;
			int s = SlotOfType(i);
			bool any = false;
			for (int r = 0; r < 4 && !any; r++) any = PickNew(s, r, none) != "";
			if (any) res = res .. (res == "" ? "" : "|") .. TypeName(i);
		}
		return res;
	}
	// an effect LegenDoom rolls on slot s at rarity r that the LD mode carries (RSLD_Reroll.PickAt's pool), not one of used
	static string PickNew(int s, int r, Array<string> used)
	{
		if (s < 0 || s > 8 || r < 0 || r > 3) return "";
		Array<string> pool;
		string key = RSLD_Data.Slots[s] .. "|" .. RSLD_Data.Rarities[r] .. "|";
		for (int i = 0; i < RSLD_Tables.Rolls.Size(); i++)
		{
			string row = RSLD_Tables.Rolls[i];
			if (row.Left(key.Length()) != key) continue;
			string eff = row.Mid(key.Length());
			bool dup = false;
			for (int k = 0; k < used.Size() && !dup; k++) dup = used[k] ~== eff;
			if (!dup && pool.Find(eff) == pool.Size() && RSLD_Reroll.Carried(eff)) pool.Push(eff);
		}
		return pool.Size() ? pool[random(0, pool.Size() - 1)] : "";
	}

	// ---- THE ONE PLACE THE KIOSK READS AND CLEARS A GUN'S LEGENDARY (lane L1 is moving legendaries from per-slot to
	// per-weapon storage, owner: "every gun can carry a legendoom effect, no shared"; when its lookup / setter lands, these
	// two bodies switch to it and nothing else in the kiosk changes). Today: 2.0.5q's per-gun store, RSLD_GunBind.
	// the rarity (-1 none) and effect ("" none) the player's gun holds
	static int, string GunLegend(Actor who, Name gun)
	{
		let b = RSLD_GunBind.Get(who);
		int i = b ? b.Find(gun) : -1;
		if (i < 0) return -1, "";
		return b.lgRar[i], b.lgEff[i];
	}
	// that gun's legendary forgotten, so the one just bought takes its place
	static void ForgetGun(Actor who, Name gun)
	{
		let b = RSLD_GunBind.Get(who);
		if (b) b.Remove(gun);
	}
}
