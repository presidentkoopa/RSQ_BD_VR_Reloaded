// Lane L2 (2026-12-07): LegenDoom 3.0 numbers for the G2 effects on the projectile and melee slots (l2_g2x.zs), each with
// the file:line it was read from (the generated numbers_g2.zs carries the bullet guns' only). Hand-written, same rows.

class RSLD_Numbers_L2 : RSLD_NumberTable
{
	static const string Rows[] =
	{
		"Blastwave|rl_dmg|160|decorate/CommonSpecialEffects.dec:1736|TNT1 A 0 A_Explode (160, 128, 0) (LDBlastwaveRocketLauncher)",
		"Blastwave|rl_rad|128|decorate/CommonSpecialEffects.dec:1736|TNT1 A 0 A_Explode (160, 128, 0)",
		"Blastwave|pr_dmg|40|decorate/CommonSpecialEffects.dec:1754|TNT1 A 0 A_Explode (40, 96, 0) (LDBlastwavePlasmaRifle)",
		"Blastwave|pr_rad|96|decorate/CommonSpecialEffects.dec:1754|TNT1 A 0 A_Explode (40, 96, 0)",
		"Blastwave|bfg_dmg|800|decorate/CommonSpecialEffects.dec:1772|TNT1 A 0 A_Explode (800, 192, 0) (LDBlastwaveBFG9000)",
		"Blastwave|bfg_rad|192|decorate/CommonSpecialEffects.dec:1772|TNT1 A 0 A_Explode (800, 192, 0)",
		"Blastwave|fi_dmg|20|decorate/CommonSpecialEffects.dec:1628|TNT1 A 0 A_Explode (20, 96, 0) (LDBlastwaveKnife)",
		"Blastwave|fi_bdmg|200|decorate/CommonSpecialEffects.dec:1646|TNT1 A 0 A_Explode (200, 96, 0) (LDBlastwaveBerserkKnife)",
		"Blastwave|cs_dmg|20|decorate/CommonSpecialEffects.dec:1664|TNT1 A 0 A_Explode (20, 96, 0) (LDBlastwaveChainsaw)",
		"TwinShot|proj_spread|1|decorate/RocketLauncher/RocketLauncher.dec FireTwinShot|A_FireCustomMissile ('LDSilentEpicRocket', frandom(-1,1), 0) (PlasmaRifle.dec, BFG9000.dec the same)",
		"TripleThreat|proj_offset|15|decorate/RocketLauncher/RocketLauncher.dec FireTripleThreat|A_FireCustomMissile ('LDSilentEpicRocket', 15, 0) / (-15) (PlasmaRifle.dec, BFG9000.dec the same)",
		"TripleThreat|fi_range|64|decorate/Fist/Fist.dec:1471|A_FireBullets (15, 0, -1, 2 * random (1,10), 'LDPowerFistPuff', FBF_EXPLICITANGLE | FBF_NORANDOM, 64)",
		"TripleThreat|cs_range|65|decorate/Chainsaw/Chainsaw.dec:1386|A_FireBullets (15+frandom(-2.8125,2.8125), 0, -1, 2 * random (1,10), 'LDChainsawPuff', FBF_EXPLICITANGLE | FBF_NORANDOM, 65)",
		"TripleThreat|cs_jitter|2.8125|decorate/Chainsaw/Chainsaw.dec:1386|15+frandom(-2.8125,2.8125)",
		"Cursed|proj_mult|4|decorate/EpicSpecialEffects.dec LDCursedRocket Damage 80 / LDRocket 20, LDCursedPlasmaBall 20 / 5 (:3859), LDCursedBFGBall 400 / 100 (:3876)|Damage 80",
		"Cursed|rk_expl_mult|4|decorate/EpicSpecialEffects.dec LDCursedRocket Death|A_Explode (512, 128, 1) / LDRocket's 128",
		"ShortRange|proj_n|3|decorate/RocketLauncher/RocketLauncher.dec FireShortRange|A_FireCustomMissile ('LDShortRangeRocket') + TNT1 AA 0 A_FireCustomMissile ('LDShortRangeRocket2', 0, 0)",
		"ShortRange|reaction|5|decorate/EpicSpecialEffects.dec LDShortRangeRocket / :3182 LDShortRangeBFGBall|ReactionTime 5 (A_Countdown every tic)",
		"Explosive|rk_puffs|4|decorate/RareSpecialEffects.dec LDExplosiveRocket Death|4 x A_SpawnItemEx ('LDSilentExplosiveBulletPuff', 32,0,0, 0,0,0, 0/90/180/270)",
		"Explosive|rk_off|32|decorate/RareSpecialEffects.dec LDExplosiveRocket Death|A_SpawnItemEx ('LDSilentExplosiveBulletPuff', 32,0,0 ...)"
	};
	override int Count() { return Rows.Size(); }
	override string Row(int i) { return Rows[i]; }
}
