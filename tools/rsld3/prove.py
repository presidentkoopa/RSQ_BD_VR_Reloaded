"""TEST ONLY (never ships): prove BD22 VR's own legendary effects (zscript/rsld/new_*.zs) on the QuestZDoom 17.3 rig.

    python3 -I tools/rsld3/prove.py <test pk3> [effects|dilate|all]

The rig is RSQ_UBQSeries weaponsets/rigws (rig.run); the load order is the LD mode's: LegenDoom 3.0, brutal22test6,
BD_VoxelPack, the test build, XMVE 1.3.1, and the LD arena (ldl_patch/tools/make_ldarena.py) last. Each effect is forced on
a gun with the probe (netevent rsld_fx:<Effect> <rarity+1>), its targets are probe monsters (rsld_target), its own probes are
netevent rsld3_* (new_fx.zs RSLD3_Handler). Read the log between 'RSLDT begin <name>' and 'RSLDT end <name>'.
Env: RIGWS (default /home/claude/rsq_ubqseries/weaponsets/rigws), IWAD, LD_PK3, BD_PK3, OUT (logs). Rig notes: BD22's Rifle
fires on a press of 3+ tics; the rig's gun hand is qz_rhand "0.25 1.3 -0.3 30 0 0" (pitch 30 = level)."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); REPO = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.environ.get('RIGWS', '/home/claude/rsq_ubqseries/weaponsets/rigws'))
os.environ.setdefault('WS_IWAD', os.environ.get('IWAD', '/mnt/user-data/uploads/DOOMWork/doom2.wad'))
os.environ.setdefault('WS_PRESET', 'rsld_debug=1')
if os.environ.get('OUT'): os.environ['WS_RUNS'] = os.environ['OUT']
import rig

def fire(n=1, hold=2, gap=20): return '; '.join('+attack; wait %d; -attack; wait %d' % (hold, gap) for _ in range(n))
def tgt(cls, d, hp, mode=2): return 'netevent rsld_target:%s %d %d %d; wait 6' % (cls, d, hp, mode)
HOME = 'netevent rsld_home -1600 0; netevent rsld_cleartargets; wait 3'
POSE = '0.25 1.3 -0.3 30 0 0'

def effects():
    S = ['wait 30', 'god', 'rsr_reload 0', 'sv_rsq_true_bullets 0', 'qz_lhand "-0.25 1.1 -0.2 30 0 0"',
         'give BrutalPistol; give Shot_Gun; give Rifle; give AmmoShell 50; give Clip1 200; give Clip2 200; give BDPistolAmmo 60', 'wait 5']
    def sec(name, gun, fx, rar, body):
        S.extend(['echo RSLDT begin ' + name, 'use ' + gun, 'wait 100', HOME, 'netevent rsld_fx:%s %d' % (fx, rar + 1), 'wait 3', body, 'wait 5', 'netevent rsld3_unbind', 'echo RSLDT end ' + name])
    sec('Juggling_RI', 'Rifle', 'Juggling', 1, tgt('Imp', 128, 3000) + '; +attack; wait 30; -attack; wait 40; netevent rsld3_tpos')
    sec('Conducting_RI', 'Rifle', 'Conducting', 2, tgt('Imp', 160, 500) + '; ' + tgt('Imp', 300, 500) + '; ' + tgt('Imp', 440, 500) + '; ' + fire(2, 4, 30))
    sec('Exposing_PI', 'BrutalPistol', 'Exposing', 2, tgt('BaronofHell2', 128, 30000) + '; ' + fire(1, 3, 20) + '; netevent rsld3_spotat; wait 2; ' + fire(1, 3, 20) + '; ' + fire(4, 3, 14))
    swing = '; '.join('qz_rhand "%s 1.3 -0.3 30 0 0"; wait 1' % x for x in ['0.0', '0.25'] * 12)
    sec('Deflecting_SG', 'Shot_Gun', 'Deflecting', 3, tgt('Imp', 700, 2000) + '; netevent rsld3_where; netevent rsld3_incoming:DoomImpBall 200; wait 40; '
        'netevent rsld3_incoming:BaronBall 300; wait 50; netevent rsld3_incoming:DoomImpBall 120; ' + swing + '; qz_rhand "%s"; wait 30; netevent rsld3_tpos' % POSE)
    # Harvesting: three kills send three shards to the gun hand, the next hit launches them
    kill = lambda d: tgt('Imp', d, 1) + '; ' + fire(1, 3, 45)
    sec('Harvesting_SG', 'Shot_Gun', 'Harvesting', 2, kill(128) + '; wait 20; netevent rsld3_shards; ' + kill(128) + '; ' + kill(128) + '; wait 20; netevent rsld3_shards; '
        + tgt('BaronofHell2', 160, 30000) + '; ' + fire(1, 3, 40) + '; netevent rsld3_shards')
    # Flipping: the toss (the off hand beside the gun rises 3.5 cm a tic against it: slow enough that a pose the rig delivers
    # two tics late is still under two tics of a punch), then four that must NOT toss: the off
    # trigger held, a fast swing (12 cm a tic: a punch), both hands raised together (aiming), the off hand holding the
    # dual pistol (+user3); then a ricochet off a hanging coin to an imp off to the side, and a two-coin chain
    LH = '0.15 %.3f -0.3 30 0 0'
    rest = '; qz_lhand "%s"; qz_rhand "%s"; wait 25' % (LH % 1.25, POSE)
    toss = lambda: '; '.join('qz_lhand "%s"; wait 1' % (LH % (1.25 + 0.035 * i)) for i in range(7)) + rest
    fast = '; '.join('qz_lhand "%s"; wait 1' % (LH % (1.25 + 0.12 * i)) for i in range(4)) + rest
    both = '; '.join('qz_lhand "%s"; qz_rhand "0.25 %.3f -0.3 30 0 0"; wait 1' % (LH % (1.25 + 0.045 * i), 1.3 + 0.045 * i) for i in range(6)) + rest
    sec('Flipping_PI', 'BrutalPistol', 'Flipping', 3, 'qz_lhand "%s"; wait 10; echo FLIP toss; ' % (LH % 1.25) + toss() + '; echo FLIP trigger held; qz_ltrigger 1; wait 2; ' + toss()
        + '; qz_ltrigger 0; wait 10; echo FLIP fast; ' + fast + '; echo FLIP both hands; ' + both + '; echo FLIP dual; +user3; wait 2; -user3; wait 40; ' + toss() + '; +user3; wait 2; -user3; wait 40; '
        + 'qz_lhand "-0.25 1.1 -0.2 30 0 0"; netevent rsld_cleartargets; netevent rsld3_side:Imp 300 -150 400; wait 4; netevent rsld3_coin 80 0 80; wait 2; ' + fire(1, 3, 30)
        + '; netevent rsld3_coin 80 0 80; netevent rsld3_coin 200 40 80; wait 2; ' + fire(1, 3, 30) + '; netevent rsld3_tpos')
    S.extend(['echo RSLDT begin Rolls', 'netevent rsld3_roll 3 3 400', 'netevent rsld3_roll 7 2 400', 'netevent rsld3_roll 3 0 100',
              'rsld_new_effects 0', 'wait 2', 'netevent rsld3_roll 3 3 100', 'wait 2', 'rsld_new_effects 1', 'echo RSLDT end Rolls', 'wait 5', 'quit'])
    return '; '.join(S)

def dilate():
    S = ['wait 30', 'god', 'rsr_reload 0', 'sv_rsq_true_bullets 0', 'give Rifle; give Clip1 200; give Clip2 200', 'wait 5', 'use Rifle', 'wait 100']
    S += ['echo RSLDT begin Dilating_watch', HOME, 'netevent rsld_fx:Dilating 4', 'wait 3', tgt('Imp', 140, 1), tgt('Imp', 230, 3000, 0),
          'netevent rsld3_watch 1 35', 'wait 36', '+attack; wait 6; -attack', 'wait 2', 'netevent rsld3_watch 1 35', 'wait 36', 'netevent rsld3_misspeed', 'wait 80', 'netevent rsld3_unbind', 'echo RSLDT end Dilating_watch']
    # the real pickup path: a legendary of ours taken like a drop, then fired
    S += ['echo RSLDT begin Pickup_Conducting', HOME, 'netevent rsld3_drop:Conducting 5 2', 'wait 20', 'netevent rsld_has:LDChaingunEffectActive', 'netevent rsld_has:LDChaingunLegendaryRare',
          tgt('Imp', 160, 500), tgt('Imp', 300, 500), tgt('Imp', 440, 500), fire(1, 4, 30), 'echo RSLDT end Pickup_Conducting']
    S += ['echo RSLDT begin Drop', 'netevent rsld_drop', 'wait 5', 'netevent rsld_count:RSLD_LegendaryPickup', 'echo RSLDT end Drop', 'wait 5', 'quit']
    return '; '.join(S)

if __name__ == '__main__':
    pk3 = os.path.abspath(sys.argv[1]); which = sys.argv[2] if len(sys.argv) > 2 else 'all'
    arena = '/tmp/rsld3_arena.wad'
    os.system('python3 -I %s %s' % (os.path.join(REPO, 'ldl_patch', 'tools', 'make_ldarena.py'), arena))
    order = [os.environ.get('LD_PK3', '/mnt/user-data/uploads/__CurrentRotationDONOTDELETE/0.99-LegenDoom_3.0.pk3'),
             os.environ.get('BD_PK3', '/mnt/user-data/uploads/DOOMWork/1.00_brutal22test6.pk3'),
             os.path.join(REPO, 'pk3', '02_BD22_VoxelPack.pk3'), pk3, os.path.join(REPO, 'pk3', '04_XMVE_MonsterExpansion1.3.1-BD22.pk3'), arena]
    for name, fn in (('rsld3_effects', effects), ('rsld3_dilate', dilate)):
        if which in ('all', name.split('_')[1]):
            t = rig.run(name, order, fn(), secs=400)
            print('\n'.join(l for l in t.splitlines() if l.startswith(('RSLDT', 'RSLD3', 'RSLD ', 'FLIP')) and 'slowed to' not in l))
