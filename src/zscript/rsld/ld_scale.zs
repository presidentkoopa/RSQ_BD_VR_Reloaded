// LEGENDARIES SCALE WITH THE COLOUR (3.0.5.1; owner 2026-12-07: "Legendaries scale with the colour", so a legendary bought
// early stays worth carrying later in the WAD).
//
// THE RULE. A hit from a gun that carries a legendary deals extra damage that grows with the CURRENT World Tier:
//     bonus = rsld_scale_step x (colours above Common) x the legendary's rarity factor
// colours above Common = the World Tier - 1, the World Tier capped at Red (10, RSQ Monsters' WORLD_TOP). Rarity factors:
// Common 1.0, Uncommon 1.25, Rare 1.5, Epic 2.0 (RarityFactor below; an unknown rarity counts as Common). With the default step
// 0.03, at Red: Common +27%, Uncommon +34%, Rare +40%, Epic +54%; at tier 1 nothing.
// It is ONE damage bonus on the hit's final damage (after the legendary's own ModifyDamage: RSLD_Handler.Outgoing). Effect
// numbers (l2_numbers.zs, numbers_*.zs) are never scaled on their own, so it stays predictable. A hit whose final damage is
// 1 or less is left alone (Annoying's "only does 1 damage", the effects that zero a hit).
// SEPARATE from RSQ Miniboss's colour power (Miniboss/zscript/rsqmb/power.zs: every player +10% a colour, any gun): the
// two multiply.
//
// WHICH GUN. The hit's pull (RSLD_Handler.FindShot), so the gun that FIRED it, read by its own legendary record the way
// Perfect, Upgrading and Hoarder read it (RSLD_Legend.Of on the shot's weapon: RSLD_L2, commit 3ef9bdc). A gun with no
// legendary has no pull and gets nothing; neither does the off hand's gun with rsld_offhand_legendary off.
//
// THE WORLD TIER is RSQ Monsters' server cvar rsq_mon_worldtier, read by name: without RSQ Monsters there is no bonus.
// RSQ Monsters' own rule (RS_Retier.zs WorldTier): its ladder switched off (rsq_mon_bdtier off) counts as tier 1 (its
// monsters stand at their mod's colours then), so no bonus either.
//
// Deterministic: no random, no consoleplayer in play code. The fraction a hit's bonus leaves (an int damage) is carried to
// the player's next hit (RSLD_Handler.scaleCarry), so small bullets get the bonus on average too.
//
// FOR A HUD (not built): RSLDP_Service (handler.zs) answers "ld_scale" for a gun class, the local player's: GetString ->
// "0.54" (the bonus as a fraction), "" for a gun with no legendary; GetDouble[UI|Data] -> the same as a number (0 for none).
// Play code: RSLD_Scale.OfGun(p, gunClass), RSLD_Scale.OfWeapon(w), RSLD_Scale.Bonus(rarity).

// The cvars, found once for the whole session (CVar.FindCVar is a lookup by name; this runs on every legendary hit).
// A Service because services are the only script objects the engine keeps for the whole session in every scope (the
// trick of rsvr_lookup.zs); a cvar from CVARINFO lives as long. Its class name holds no service name anything asks for.
class RSLD_ScaleCv : Service
{
	CVar on, step, world, ladder;
	bool looked;

	clearscope static RSLD_ScaleCv Get()
	{
		let k = RSLD_ScaleCv(Service.Find("RSLD_ScaleCv"));
		if (k && !k.looked)
		{
			k.on = CVar.FindCVar('rsld_scale');
			k.step = CVar.FindCVar('rsld_scale_step');
			k.world = CVar.FindCVar('rsq_mon_worldtier');	// RSQ Monsters (absent: no bonus)
			k.ladder = CVar.FindCVar('rsq_mon_bdtier');		// RSQ Monsters' World Tier Ladder switch
			k.looked = true;
		}
		return k;
	}
}

class RSLD_Scale
{
	const TOP = 10;			// Red: RSQ Monsters' WORLD_TOP, the top for normal maps
	const STEP_MAX = 0.10;	// the menu's slider top

	// rarity 0 Common .. 3 Epic (RSLD_Data.Rarities); -1 (unknown) as Common
	clearscope static double RarityFactor(int rarity)
	{
		if (rarity >= 3) return 2.0;	// Epic
		if (rarity == 2) return 1.5;	// Rare
		if (rarity == 1) return 1.25;	// Uncommon
		return 1.0;						// Common (or unknown)
	}

	// the World Tier now, 1..TOP; 1 without RSQ Monsters or with its ladder off
	clearscope static int Tier()
	{
		let k = RSLD_ScaleCv.Get();
		if (!k || !k.world) return 1;
		if (k.ladder && !k.ladder.GetBool()) return 1;
		return clamp(k.world.GetInt(), 1, TOP);
	}

	// the bonus (a fraction: 0.54 = +54%) a legendary of this rarity gets now; 0 with rsld_scale off
	clearscope static double Bonus(int rarity)
	{
		let k = RSLD_ScaleCv.Get();
		if (!k || (k.on && !k.on.GetBool())) return 0;
		double st = k.step ? clamp(k.step.GetFloat(), 0.0, STEP_MAX) : 0.03;
		return st * (Tier() - 1) * RarityFactor(rarity);
	}

	// the bonus of a gun's own legendary (0 when it carries none)
	clearscope static double OfWeapon(Weapon w)
	{
		if (!w) return 0;
		string e; int r, l;
		[e, r, l] = RSLD_Legend.Of(w);
		return e == "" ? 0 : Bonus(r);
	}

	// by class name, any copy of the gun; the player need not carry it (RSLD_Legend.OfGun)
	static play double OfGun(PlayerPawn p, string gunClass)
	{
		string e; int r, l;
		[e, r, l] = RSLD_Legend.OfGun(p, gunClass);
		return e == "" ? 0 : Bonus(r);
	}

	// a hit of pull s: the firing gun's own legendary; a gun gone since it fired (a rocket still flying) by the pull's own
	static play double OfShot(RSLD_Shot s)
	{
		if (!s || s.effName == "") return 0;
		if (s.weapon) return OfWeapon(s.weapon);
		return Bonus(s.rarity);
	}
}
