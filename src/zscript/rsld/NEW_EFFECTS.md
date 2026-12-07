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
- **Deflecting vs RSQ Melee / ShieldSaw:** swatting with your body is Melee's (Swat Back, the Guard's reflect) and the
  shield plate's deflect is ShieldSaw's. Deflecting is GUNS ONLY (slots 2-4; it does nothing on fists, the axe or the
  chainsaw), and a projectile Melee or ShieldSaw already sent back is the player's, so it is never taken twice.
- **Juggling vs RSQ Melee's Juggle:** Melee's is a glove uppercut re-lifted by punches (Gun Bonsai VR's Juggle);
  ours is the guns'. A monster a glove of this player launched is left to Melee while it flies (asked by name:
  `RSQML_Service` "launch.age"). The names are close; the owner keeps ours (2026-12-07).
- **Dilating vs RSQ SlowMo:** SlowMo owns slowing the world's time. The bubble is a place, not the clock: while
  SlowMo's slow motion runs (`RSQSM_Service` "slowmo.active") the bubble adds none of its own and lets go of the
  projectiles it slowed, so the two never stack; it takes over again when SlowMo's ends.
- **Flipping vs the off-hand mods:** every RSQ off-hand move is a button (Grapple's, Distance Grab's and Melee's grip,
  the off trigger) or a fast swing (Melee's punches from 2 m/s). The toss is neither: a slow rise (1 to 2 m/s, under
  Melee's Punch Min Speed, read from its cvar) of a free hand that starts beside the gun hand and rises against it. It
  stands down while the off hand holds a gun or presses its trigger or alt, steadies the gun, or while Distance Grab
  holds anything ("hold.full"), Melee's Guard is up or its Headlock has the grip ("guard", "headlock.claim"), or
  Grapple's hook is busy ("g2.mode"). RSQ Grenade stands down for BD22 VR's own grenade, so it is never live here.
- **Harvesting vs RSQ VisualRewards' Kill Rewards:** those fly health / armour / ammo / gold bits from kills to you as
  pickups; a shard is an attack kept at the gun hand (teal, orbiting the wrist), so the two read differently.
- Exposing and Conducting: no RSQ mod has weak spots or chained lightning (only ideas in Score's notes).
- Chains, shards and ricochets never go to BD22's dying bodies (Dying_* actors: +ISMONSTER, 9999 health, no
  COUNTKILL) (new_fx.zs `RSLD_NewFx.Foe`).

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

### 2. Exposing (Rare) — BUILT, rig-verified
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

### 3. Conducting (Rare) — BUILT, rig-verified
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

### 4. Juggling (Uncommon) — BUILT, rig-verified
*Fantasy:* shoot them into the air and keep them there.
- A hit lifts a monster (not a boss, mass under 1000, not a flyer): its upward speed is raised by 0.35 x damage x
  100 / mass, 3 to 9 a pull. While a juggled monster is off the ground, your hits do 1.5x and keep it up.
- Guns: Pistols (2), Shotguns (3), SSG (4), Chaingun family (5), Plasma (7).
- Quest cost: nothing per tic; a few particles on a launch.
- Not in LegenDoom: Heavy is horizontal knockback; Gravitic slows and grounds.
- Rig: the Rifle lifts an imp 7.0 a tic; the next rounds while it is up do 20 -> 30 and keep it up (9.0).

### 5. Dilating (Epic) — BUILT, rig-verified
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

### 6. Harvesting (Rare) — BUILT, rig-verified
*Fantasy:* kills leave soul shards orbiting your gun hand; the next hit sends them all into the target.
- A kill sends a teal shard from the body to the hand that fired (you watch it come); it orbits the controller around
  the barrel's axis, 6 units out (at most 3 per hand: the stock is read by looking at your own wrist, no HUD). The next
  pull that hits a living monster launches every orbiting shard at it, 3 tics apart: each homes in and does 15 (BD22's
  Plasma type). A shard whose target died seeks the nearest monster within 384 once, else it fades. Shards wait,
  hidden, while another gun is in that hand; they are lost on death or a new map.
- Guns: Chainsaw family (1), Shotguns (3), SSG (4), Rocket family (6).
- Quest cost: at most 3 small actors per hand, moved once a tic; one trail particle a tic while one flies.
- Not in LegenDoom: nothing in LegenDoom stores an attack from kills on your body.
- Rig: three shotgun kills send three shards that reach the hand in 10 tics and orbit 6.0 from it; the next hit on a
  Baron launches all three: 15, 15, 15 (29883 -> 29838). In the frames a shard is a teal glow at the wrist (its size
  was cut to about 10 cm after the first frames).

### 7. Flipping (Epic) — BUILT, rig-verified (VR only)
*Fantasy:* toss a coin up with your free hand beside the gun; shoot the coin and the shot bounces to the nearest enemy.
- THE TOSS: the off hand is free (empty hands or the free fist; no gun, no trigger or alt, not steadying the gun),
  starts within 12 units (~35 cm) of the gun hand, and rises against the gun hand by 2.4+ units over 3 tics (about
  1 m/s or more), on average slower than RSQ Melee's slowest punch and with no tic faster than two tics of one.
  15 tics between tosses, 2 coins at once. The coin flies up 5.5 a tic with the hand's sideways motion under a
  quarter gravity (about 1.2 s, 1.5 m up), spinning gold, then lands and fades.
- THE SHOT: a pellet whose line from the drawn muzzle passes within 10 units of a coin, nothing in between, ends at
  the coin and bounces: to the player's other coin in the air first if one is in sight within 640 (x2 again), then
  to the nearest enemy in sight within 1024, for 2x its damage (4x through two coins). Gold tracers on every leg.
- Guns: Pistols (2), the shotgun slot (3: the shotguns and the Revolver).
- Quest cost: per tic while held, two hand positions (no trace); a line test per coin per pellet only while a coin is up.
- Not in LegenDoom: no LegenDoom effect uses the free hand or bends a shot.
- Rig: the toss (3.5 cm a tic beside the gun) throws a coin; four that must not do not: off trigger held, a fast
  swing (12 cm a tic), both hands raised together, the dual pistol in the off hand. A coin hung 80 units out
  bounces a pistol round to an imp 150 units to the side: 14 x2 = 28; through two coins: 14 x4 = 56. In the frames
  the coin is a small gold disc.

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

### 10. Resonating (Rare) — DESIGN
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
| Harvesting  | Rare      | 1 Chainsaw, 3 Shotgun, 4 SSG, 6 Rocket                     |
| Flipping    | Epic      | 2 Pistol, 3 Shotgun / Revolver                             |
| Dilating    | Epic      | 5 Chaingun, 6 Rocket, 7 Plasma, 8 BFG                      |

A drop of rarity r on slot s takes one of these whose rarity is r and whose slots include s. The kiosk sells up to
Rare (as for LegenDoom's), so the Epics come from Boss drops.

## Cut
- **Tethering** (a harpoon line from the gun; yank the controller back and the monster flies to you): cut by the owner
  on 2026-12-07. Pulling monsters to the player is the mechanic he took out of RSQ Grapple on 11-24 ("no more yank, no
  more pull monsters to me"), and a sharp gun-hand pull-back is also a pump, a reload or a recoil motion.

## Next, for the owner's go
1. **Resonating**: our Conducting reacting with LegenDoom's Igniting / Freezing (an overload blast): makes the two
   effect sets play together.
2. **Hurling**: a kill bowls the body down the line of the shot.
