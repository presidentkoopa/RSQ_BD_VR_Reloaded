# BD22 VR's own legendary effects (lane L3)

LegenDoom 3.0's 180 effects were written for a flat screen: almost all of them change a number (damage, fire rate,
ammo) or add a flat-screen visual. These are new legendary effects written for BD22 VR in VR: things you see happen
in 3D space around you and your target, that start at the real muzzle in your real hand, and that ask your body to
do something (swat, yank, aim at a point, dodge). They live entirely in this mod (zscript/rsld/new_*.zs); LegenDoom
is not changed. Each is an `RSLD_Fx_<Name>` class on the same shot context as the LegenDoom ports (core.zs).

## How they reach a gun
- **Rolled:** when a legendary drop or a kiosk offer is made, with chance `rsld_new_chance` (default 25%) its
  effect is swapped for one of these, picked from the ones that fit the drop's slot and rarity (table below). Off
  entirely with `rsld_new_effects 0` (Options > LegenDoom x BD22 VR > BD22 VR Effects). A gun you already carry
  keeps its effect.
- **Stored:** like every legendary, in the gun's own record (RSLD_GunBind, lane L1's per-weapon storage,
  l1_legend.zs); each hand fires with its gun's record. LegenDoom's slot mirror gets the EffectActive and rarity
  tokens (its rarity colour and HUD work) but no effect token, since LegenDoom has none for these.
- **Named:** LANGUAGE.rsld3 holds `LD_FX_TITLE_<Name>` / `LD_FX_DESCR_<Name>` so the kiosk, the HUD name and the
  pickup message read them like LegenDoom's own.
- **Rig:** `netevent rsld_fx:<Name> <rarity+1>` forces one on the held gun (through the same binding a pickup makes);
  `tools/rsld3/prove.py <test pk3>` runs every check below (rig only: none of this is headset-confirmed yet).
- **LegenDoom's pickup screen** has no page for an effect it does not know (it prints "fuck it broke"), so it is not
  shown for ours; new_fx.zs `Announce` prints the name and the first line of the description instead, once per gun.

## Overlap with the RSQ mods (rsq_ubqseries WHO_OWNS_WHAT.md: one home per mechanic)
- **Tethering vs RSQ Grapple: ON HOLD.** Pulling monsters to the player is Grapple's mechanic, and the owner took it
  out of Grapple on 11-24 ("no more yank, no more pull monsters to me"). A sharp gun-hand pull-back can also be a
  pump, a reload or a recoil motion. Tethering's code stays (the probe can force it) but it is never rolled
  (rarity -1 in new_fx.zs) until the owner decides.
- **Deflecting vs RSQ Melee / ShieldSaw:** swatting with your body is Melee's (Swat Back, the Guard's reflect) and the
  shield plate's deflect is ShieldSaw's. Deflecting is GUNS ONLY (slots 2-4; it does nothing on fists, the axe or the
  chainsaw), and a projectile Melee or ShieldSaw already sent back is the player's, so it is never taken twice.
- **Juggling vs RSQ Melee's Juggle:** Melee's is a glove uppercut re-lifted by punches (Gun Bonsai VR's Juggle);
  ours is the guns'. A monster a glove of this player launched is left to Melee while it flies (asked by name:
  `RSQML_Service` "launch.age"). The names are close; the owner may want ours renamed (Uplifting?).
- **Dilating vs RSQ SlowMo:** SlowMo owns slowing the world's time. The bubble is a place, not the clock: while
  SlowMo's slow motion runs (`RSQSM_Service` "slowmo.active") the bubble adds none of its own and lets go of the
  projectiles it slowed, so the two never stack; it takes over again when SlowMo's ends.
- Exposing and Conducting: no RSQ mod has weak spots or chained lightning (only ideas in Score's notes).

## The concepts

Status: **BUILT** = implemented and rig-tested; **DESIGN** = awaiting the owner's go.

### 1. Deflecting (Epic) — BUILT, rig-verified
*Fantasy:* swat fireballs back with your gun. The barrel is a bat.
- While the gun is in a hand, a hostile projectile whose path this tic passes within 10 units + its radius of the
  gun's barrel (the segment from the controller to the drawn muzzle, extended 8 units past it) is turned around:
  it becomes yours, flies where the BARREL POINTS (aim the return with your wrist), at 1.25x its speed, with 2x
  damage. A swing (the muzzle moving 6+ units in the last tic, about 6 m/s) makes it a home run: 1.6x speed,
  3x damage. A seeker (Revenant rocket) seeks its own shooter.
- Guns: Pistols (2), Shotguns (3), SSG (4). Not fists, the axe or the chainsaw (RSQ Melee's, above).
- VR hook: RSQ_Muzzle.Where / OffWhere (the drawn muzzle), RSVR_VRHand.HandPos / HandDir (the barrel).
- Quest cost: per tic per hand holding it, a distance test against each monster projectile in flight (Doom's
  projectiles are not in the blockmap, so RSLD3_Handler lists them as they spawn: a push per spawn, one pass a tic
  over the short list; BD22's gore and its MonsterTargetCheck probes, MISSILE with no damage, are dropped). 12-22
  particles on a deflection.
- Rig: an imp ball and a baron ball fired at the muzzle are sent back (12.0 / 7.1 units from the barrel) and hit
  their imp for 2x (9 -> 18); with the rig hand swung 8.5 units a tic, a HOME RUN (16 a tic, 3 -> 9 = 3x); a real
  BD22 imp's FireBall_SlaughterFest is deflected too.
- Not in LegenDoom: Shielding is a passive wall that absorbs; Redirecting bends YOUR shots. Nothing in LegenDoom
  touches enemy projectiles with your hands.

### 2. Tethering (Epic) — BUILT, rig-verified, ON HOLD (overlaps RSQ Grapple: never rolled)
*Fantasy:* a harpoon line from your gun to what you shot; yank the gun back and the monster comes flying to you.
- A pull that damages a monster ties a glowing line from the muzzle to its chest (one per hand; a new hit moves
  it). It lasts 5 s, breaks past 1024 units or when the monster dies.
- Yank: the muzzle moves 9+ units in 3 tics AWAY from the target (a sharp pull back, about 3 m/s): the monster is
  thrown at you on a short arc (speed = distance / 18, 6 to 24 units a tic, 7 up), scaled by 400 / mass for
  heavies (mass > 400), at least 4; bosses and mass 1000+ only flinch (forced pain). The line snaps. For 35 tics
  after a yank your hits on it do 2x (the catch-and-blast).
- Flat play (no VR): the yank fires on its own 20 tics after the line attaches.
- Guns: Shotguns (slot 3), SSG (4).
- VR hook: the drawn muzzle, the controller's speed. The camera never moves (owner: nothing moves the VR camera).
- Quest cost: 8 textured particles every 2 tics per live line; hand distance math per tic while held.
- Not in LegenDoom: Vacuum pulls monsters toward a projectile's path; nothing is driven by your hand's motion.
- Rig: a shotgun hit ties the line (320 units); the rig hand pulled back 35 cm in a tic reads 12.0 back: YANK, the
  imp is thrown from 426 units at 23.7 a tic and lands 35 units from the player 20 tics later.

### 3. Exposing (Rare) — BUILT, rig-verified
*Fantasy:* your first hit opens a glowing weak spot on the monster; shoot THAT point for a critical.
- A hit on a monster without a spot opens one: a small gold glow on its body on the side facing you (its angle
  within 50 degrees of you, at 35-85% of its height), turning with the monster. A pellet whose impact point is
  within max(8, 45% of the monster's radius) of the spot is a CRITICAL: +2x that pellet's damage (3x in all),
  the spot bursts (gold sparks, a ring), and a new spot opens elsewhere 12 tics later.
- At most 4 monsters carry a spot at once (the oldest is dropped). A spot closes after 10 s without a hit.
- Guns: Pistols (slot 2), Chaingun family (5: rifles, MG42, minigun, sniper).
- VR hook: where your round really lands in 3D (OnPelletEnd's impact point): leaning and aiming at a point.
- Quest cost: one small actor per marked monster (max 4), moved each tic.
- Not in LegenDoom: every LegenDoom damage rule is a flat multiplier; none cares where you hit.
- Rig: the spot opens on a Baron; a round landing 1.7 from it is CRITICAL (+28 on 14); rounds 18-20 units off are not.
  In the frames the spot reads as a gold ring on the body.

### 4. Conducting (Rare) — BUILT, rig-verified
*Fantasy:* lightning from your muzzle leaps through the crowd.
- A pull's first hit on a monster arcs on: to the nearest other hostile monster within 320 units that the last
  one can see, then on from there, 3 jumps, 3 tics apart, for 60% / 45% / 30% of that first hit's damage (at
  least 4), never the same monster twice. One chain per hand per 6 tics (rapid fire).
- Every jump is a jagged bolt of particles drawn in 3D (and one from your muzzle to the first target).
- Guns: Pistols (2), Chaingun family (5), Plasma family (7).
- Quest cost: one BlockThingsIterator of radius 320 per jump (at most 3 per chain, at most ~6 chains a second),
  a particle every 4 units of bolt (80 for a 320-unit jump, 5 tics), no lights.
- Rig: the Rifle's hit on the first of three imps jumps 133 and 140 units, 12 and 9 damage (60% / 45% of 20); also
  from a legendary taken as a drop (the real pickup path). In the frames the bolt from the muzzle is a jagged
  cyan-white line.
- Not in LegenDoom: no LegenDoom effect chains between enemies (Arcing is bouncing grenades).

### 5. Juggling (Uncommon) — BUILT, rig-verified
*Fantasy:* shoot them into the air and keep them there.
- A hit lifts a monster (not a boss, mass under 1000, not a flyer): its upward speed is raised by 0.35 x damage x
  100 / mass, 3 to 9 a pull. While a juggled monster is off the ground, your hits do 1.5x and keep it up.
- Guns: Pistols (2), Shotguns (3), SSG (4), Chaingun family (5), Plasma (7).
- Quest cost: nothing per tic; a few particles on a launch.
- Not in LegenDoom: Heavy is horizontal knockback; Gravitic slows and grounds.
- Rig: the Rifle lifts an imp 7.0 a tic; the next rounds while it is up do 20 -> 30 and keep it up (9.0).

### 6. Dilating (Epic) — BUILT, rig-verified
*Fantasy:* a kill opens a bubble of slowed time where it died; inside it monsters and their fireballs crawl, so
you can step around them, Matrix-style.
- A kill opens a sphere of radius 192 for 3 s at the victim. Inside it monsters act at 1/3 speed (their states
  hold 2 tics of every 3) and hostile projectiles fly at 1/4 speed (restored when they leave or the bubble ends).
  Your own shots are not slowed. At most 2 bubbles (the oldest closes). BD22's SLOWON / SLOWOFF sounds.
- Guns: Chaingun family (5), Rocket family (6), Plasma (7), BFG family (8).
- Quest cost: one thinker per bubble: one BlockThingsIterator of radius 192 per tic (monsters), a pass over the
  monster projectiles in flight; three particle rings (68 particles) every 4 tics, none within 64 units of the eyes.
- Rig: a walking imp makes 17 state changes and walks 78 units in 35 tics; inside the bubble 5 and 43 (its
  knockback included); an imp ball crossing it slows 10 -> 2.5 a tic, a real BD22 FireBall_ 16 -> 4.
- Not in LegenDoom: Chronostrike freezes the whole world at map start; Stasis stuns forever. This is a place in
  the room, born from a kill, that you can see and use.

### 7. Harvesting (Rare) — DESIGN
*Fantasy:* kills leave soul shards orbiting your gun hand; the next hit sends them all into the target.
- Each kill adds a shard (max 3) that orbits the controller at 8 units; the next pull that hits launches every
  shard from the hand as a homing seeker (15 damage each) at that target.
- VR hook: the orbit is around YOUR wrist, so the stock is visible without a HUD. Cost: up to 3 actors.

### 8. Hurling (Uncommon) — DESIGN
*Fantasy:* a kill sends the body flying down the line of the shot, bowling over what stands behind.
- The dying monster gets the shot's direction x 18 units a tic; it damages (speed / 2) and knocks back the first
  monster it touches. Shotguns, SSG, rockets.

### 9. Dramatic (Rare) — DESIGN
*Fantasy:* the last round of a magazine goes off in slow motion.
- Firing the magazine's last round opens a Dilating bubble on YOU (radius 512, 1.5 s); its round leaves a
  visible tracer. Magazine guns (pistols, rifles, shotguns with a tube).
- Overlap: slow motion of the world is RSQ SlowMo's. Built, it would ask SlowMo for the slow by name
  (`RSQSM_Service` "start", reason "LAST ROUND") when SlowMo is loaded, and use its own bubble only without it.

### 10. Flipping (Epic) — DESIGN
*Fantasy:* flick a coin into the air with your free hand; shoot the coin and the shot bounces to the nearest
enemy for 2x.
- An off-hand flick (free hand moving up 8+ units a tic, trigger pressed) throws a coin with the hand's velocity;
  a round passing within 8 units of it is re-fired from the coin at the nearest hostile monster (x2, then x4 for
  a coin chain). Pistols and the revolver. Needs a free off hand.

### 11. Resonating (Rare) — DESIGN
*Fantasy:* elemental reactions. Hits leave a charge (visible arcs); a monster charged by Conducting that is then
set on fire or frozen by LegenDoom's Igniting / Freezing overloads (a blast of 3x the hit). A layer that makes
LegenDoom's elemental effects react with ours.

## Rarity and guns (what the roll picks from)

| Effect      | Rarity    | Slots (LegenDoom's weapon groups)                          |
|-------------|-----------|------------------------------------------------------------|
| Juggling    | Uncommon  | 2 Pistol, 3 Shotgun, 4 SSG, 5 Chaingun, 7 Plasma           |
| Conducting  | Rare      | 2 Pistol, 5 Chaingun, 7 Plasma                             |
| Exposing    | Rare      | 2 Pistol, 5 Chaingun                                       |
| Deflecting  | Epic      | 2 Pistol, 3 Shotgun, 4 SSG                                 |
| Tethering   | ON HOLD   | (3 Shotgun, 4 SSG when the owner says so)                  |
| Dilating    | Epic      | 5 Chaingun, 6 Rocket, 7 Plasma, 8 BFG                      |

A drop of rarity r on slot s takes one of these whose rarity is r and whose slots include s. The kiosk sells up to
Rare (as for LegenDoom's), so the Epics come from Boss drops.

## Next, for the owner's go
1. **Harvesting**: the shard orbit around the real wrist is the most VR-native of the designs (a stock you read by
   looking at your hand). About 3 actors; no RSQ overlap found.
2. **Flipping**: the coin flick with the free hand and the ricochet shot; the best skill toy, but it needs a free off
   hand and a throw read (Gestures' "reading the hands" could answer it by name).
3. **Tethering**: built and proven, waiting on the Grapple question (keep it held, roll it, or move the pull into
   RSQ Grapple as an upgrade and drop it here).
