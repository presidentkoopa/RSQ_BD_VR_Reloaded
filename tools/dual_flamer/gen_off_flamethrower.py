"""gen_off_flamethrower.py (2.0.6c) -> src/DECORATE.rsqdualfl, src/MODELDEF.rsqdualfl, and the off-hand flamer's Gun Card
blocks in src/MODELDEF.rsqgc / src/RSQGCOFF.rsq

The off-hand Flamethrower (owner 2026-12-03: "the flamethrower ... doesn't behave correctly in the offhand and doesn't seem
to ever want to reload"). Before this, BD22's Flamethrower2 went into the off hand AS ITSELF (it had no off-hand copy), so
there it ran the main gun's code: it fired straight from the Gas pouch past the canister, its Reload asked the hand reload
for the MAIN hand's gun (refused: the off hand was not empty) and so never reloaded, it took the main hand's Reload-key
token, and its looping CHAN_WEAPON sounds fought the main gun's. RSQ_Off_Flamethrower2 is the off-hand copy made the way
every copy is (DECORATE.rsqdual, tools/dual_minigun/gen_off_minigun.py): the gun itself, renamed, its own magazine, the
off hand only. Generated from src/actors/Weapons/Flamethrower.dec, so it fires, spreads and burns exactly as the gun does.
What changes, and why:
  - its canister is RSQ_GasOff (100, as the main gun's real canister, counters.zs CAP), its AmmoType2; the Gas reserve is
    shared, its AmmoType1. Each flame takes one from the canister (A_TakeInventory before A_FireCustomMissile, which no
    longer uses ammo: that would spend the shared pouch and read as a main-hand shot in counters.zs RealTick). Its empty
    checks read the canister; mid-burst an empty canister ends the stream (RSQ_OffDry);
  - its Reload tops the canister up from the pouch (RSQ_OffFillFlamethrower2, counters.zs OffFill) at the hand reload's
    canister sounds; the hand-reload states (RSR_*, RSQ_StockFill) are left out: a gun in the off hand reloads by the
    gesture or the Reload button;
  - the reload key's token is the main hand's (as in every copy: OverlayID 1000000 never takes it);
  - its looping sounds (idle hiss, stream) play on a channel of their own (4402, A_StartSound) instead of CHAN_WEAPON, so
    the two hands' guns no longer cut each other's sounds.
The model blocks: MODELDEF.bd.txt's and MODELDEF.rsqdual's Flamethrower2 blocks under RSQ_Off_Flamethrower2. The Gun Card
blocks: MODELDEF.rsqgc's Flamethrower2 blocks under RSQ_Off_Flamethrower2 (the RSQ UBQ Series' gen_modelcard.py writes
each off-hand copy's blocks as its gun's, renamed; checked for the Minigun, Rifle and Pistol copies), added once.
Run from the repo root: python tools/dual_flamer/gen_off_flamethrower.py"""
import os, re
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'src')
rd = lambda p: open(os.path.join(SRC, p), encoding='latin-1').read()
wr = lambda p, s: open(os.path.join(SRC, p), 'w', encoding='latin-1', newline='\n').write(s)

MAG = 'RSQ_GasOff'
CHAN = '4402'		# the off flamer's own sound channel (A_StartSound takes any channel number)

dec = rd('actors/Weapons/Flamethrower.dec')
i = dec.index('ACTOR Flamethrower2 : BrutalWeapon')
j = dec.index('ACTOR PuristFlamethrower2')
body = dec[i:j]
st = body.index('\tStates\n\t{')
states = body[st:]
# the hand-reload states and the posefix Reload go: a new Reload below
a = states.index('\t// posefix rsr (1.97)'); b = states.index('\tKickFlash:')
assert a < states.index('\tReload:') < states.index('\tRSQ_StockFill:') < b
states = states[:a] + states[b:]

out = []
lines = states.split('\n')
label = None
n_take = 0
for k, ln in enumerate(lines):
    m = re.match(r'^\t(\w+):', ln)
    if m:
        label = m.group(1)
    if 'RSQ_Empty_Flamethrower2' in ln:
        nxt = lines[k + 1] if k + 1 < len(lines) else ''
        if label in ('Ready', 'Ready3'):
            # kept as a no-op so the offsets into Ready (Hold's "Goto Ready+7") still land on BD22's own state
            out.append('\t\t"####" "#" 0\t// (the main gun\'s empty-canister guard: this hand\'s canister goes dry instead)')
        elif label == 'Hold':
            out.append('\t\t"####" "#" 0 A_JumpIf(CountInv("%s") < 1, "RSQ_OffDry")\t// the canister ran dry mid-burst' % MAG)
            if 'A_FireCustomMissile("Flamethrower' in nxt:
                out.append('\t\t"####" "#" 0 A_TakeInventory("%s", 1)\t// the flame\'s fuel, from this hand\'s canister' % MAG)
                n_take += 1
        elif label == 'Fire':
            pass		# Fire's canister check (the A_JumpIfNoAmmo above it, below) already sends it to NoAmmo
        else:
            raise SystemExit('RSQ_Empty_Flamethrower2 in an unexpected state: %s' % label)
        continue
    if 'A_JumpIfInventory("Reloading", 1, "Reload")' in ln:
        ln = ln.replace('A_JumpIfInventory("Reloading", 1, "Reload")', 'A_JumpIf(OverlayID() != 1000000 && CountInv("Reloading") > 0, "Reload")')
    out.append(ln)
states = '\n'.join(out)

n_fire = len(re.findall(r'A_FireCustomMissile\("FlamethrowerProjectileNew\d?", 0, 1,', states))
states = re.sub(r'A_FireCustomMissile\("(FlamethrowerProjectileNew\d?)", 0, 1,', r'A_FireCustomMissile("\1", 0, 0,', states)
assert n_fire == n_take == 12, (n_fire, n_take)
states = re.sub(r'A_JumpIfNoAmmo\("(\w+)"\)', r'A_JumpIf(CountInv("%s") < 1, "\1")' % MAG, states)
n_loop = len(re.findall(r'A_PlaySound\("([^"]+)", CHAN_WEAPON, 1, 1\)', states))
states = re.sub(r'A_PlaySound\("([^"]+)", CHAN_WEAPON, 1, 1\)', r'A_StartSound("\1", %s, CHANF_LOOPING | CHANF_NOSTOP)' % CHAN, states)
states = states.replace('A_StopSound(CHAN_WEAPON)', 'A_StopSound(%s)' % CHAN)
assert 'CHAN_WEAPON' not in states and 'JumpIfNoAmmo' not in states and 'RSR_' not in states and 'RSQ_Empty' not in states
assert ', 0, 1,' not in re.sub(r'(?m)^\s*//.*$', '', states).replace('A_FireCustomMissile("Shotgunparticles2"', '')
assert 'Goto Ready+7' in states

reload = '''	Reload:		// gen_off_flamethrower.py: the canister tops up from the pouch (zscript/rsq/counters.zs OffFill)
		"####" "#" 0 A_JumpIfInventory("%(mag)s", 0, "Ready")	// full
		"####" "#" 0 A_JumpIf(CountInv("Gas") - CountInv("RSQ_Lent_Flamethrower2") > 0, "RSQ_OffFill")	// fuel in the pouch (the main flamer's lent rounds are its own)
		Goto Ready	// nothing in the pouch
	RSQ_OffFill:
		"####" "#" 0 A_StopSound(%(chan)s)
		"####" "#" 0 A_PlaySound("rsr/canout", 5)
		"####" "#" 10 A_WeaponReady(WRF_NOFIRE | WRF_NOBOB)
		"####" "#" 0 A_GiveInventory("RSQ_OffFillFlamethrower2", 1)
		"####" "#" 0 A_PlaySound("rsr/canin", 5)
		"####" "#" 8 A_WeaponReady(WRF_NOFIRE | WRF_NOBOB)
		Goto Ready
	RSQ_OffDry:	// the canister ran dry mid-burst: the stream stops (Ready finds it dry: ReadyDry stops the hiss)
		"####" A 0 A_PlaySound("Flamer/stop", 5)
		Goto Ready
''' % {'mag': MAG, 'chan': CHAN}
states = states.replace('\tStates\n\t{\n', '\tStates\n\t{\n' + reload, 1)
hdr = '''// 2.0.6c GENERATED by tools/dual_flamer/gen_off_flamethrower.py from actors/Weapons/Flamethrower.dec. Do not edit by hand.
// The off-hand copy of BD22's Flamethrower (owner 2026-12-03: it misbehaved in the off hand and never reloaded there), made
// as every copy in DECORATE.rsqdual is: the gun, renamed, its own canister, the off hand only. The same flames, spread,
// damage and rate. See the script's header for every change.
ACTOR %(mag)s : Ammo
{
	Inventory.Amount 0
	Inventory.MaxAmount 100
	Ammo.BackpackAmount 0
	Ammo.BackpackMaxAmount 100
	+INVENTORY.IGNORESKILL
}

ACTOR RSQ_Off_Flamethrower2 : Flamethrower2
{
	Tag "Off-hand Flamethrower"
	Weapon.AmmoGive1 0
	Weapon.AmmoGive2 0
	Weapon.SelectionOrder 99999
	+WEAPON.OFFHANDWEAPON
	-WEAPON.NOHANDSWITCH	// it passes between hands; in the main hand it becomes its gun (dual.zs Hands)
	+WEAPON.CHEATNOTWEAPON

	Weapon.AmmoType1 "Gas"
	Weapon.AmmoType2 "%(mag)s"
	Weapon.AmmoUse2 0
	-INVENTORY.UNDROPPABLE
	Inventory.PickupSound "Flamer/select"
	Inventory.PickupMessage "$GOTFLAMETHROWER"
	Obituary "$OBBD_FLAMETHROWER"
''' % {'mag': MAG}
wr('DECORATE.rsqdualfl', hdr + states.rstrip() + '\n')

# the model blocks
blocks = []
for f in ('MODELDEF.bd.txt', 'MODELDEF.rsqdual'):
    txt = rd(f)
    for m in re.finditer(r'(?m)^Model Flamethrower2\s*\n\{.*?\n\}', txt, flags=re.S):
        blocks.append('// from %s\n' % f + re.sub(r'^Model Flamethrower2', 'Model RSQ_Off_Flamethrower2', m.group(0)))
assert len(blocks) == 7, len(blocks)
md = '// 2.0.6c GENERATED by tools/dual_flamer/gen_off_flamethrower.py: the off-hand Flamethrower uses its gun\'s own model blocks.\n\n' + '\n\n'.join(blocks) + '\n'
wr('MODELDEF.rsqdualfl', md)

# the Gun Card blocks (once), after the off-hand Minigun's, and the off-hand list
gc = rd('MODELDEF.rsqgc')
n_gc = 0
if not re.search(r'(?m)^Model RSQ_Off_Flamethrower2\b', gc):
    src = [m.group(0) for m in re.finditer(r'(?m)^Model Flamethrower2\s*\n\{.*?\n\}', gc, flags=re.S)]
    assert len(src) == 38, len(src)
    last = list(re.finditer(r'(?m)^Model RSQ_Off_Minigun\s*\n\{.*?\n\}', gc, flags=re.S))[-1]
    add = '\n\n' + '\n\n'.join(re.sub(r'^Model Flamethrower2', 'Model RSQ_Off_Flamethrower2', s) for s in src)
    gc = gc[:last.end()] + add + gc[last.end():]
    wr('MODELDEF.rsqgc', gc)
    n_gc = len(src)
off = rd('RSQGCOFF.rsq')
if not re.search(r'(?m)^RSQ_Off_Flamethrower2$', off):
    off = re.sub(r'(?m)^RSQ_Off_Minigun$', 'RSQ_Off_Minigun\nRSQ_Off_Flamethrower2', off, count=1)
    assert 'RSQ_Off_Flamethrower2' in off
    wr('RSQGCOFF.rsq', off)
print('DECORATE.rsqdualfl: %d flames from the canister, %d looping sounds moved; MODELDEF.rsqdualfl: %d blocks; Gun Card blocks added: %d'
      % (n_take, n_loop, len(blocks), n_gc))
