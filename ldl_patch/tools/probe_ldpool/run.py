# rig driver for the probe: run.py <log name> <build pk3> <1: with LegenDoom> "<console script>" <secs> [extra pk3s, comma separated]
import sys, os
sys.path.insert(0, os.environ.get('RIGWS', '/home/claude/rsq_ubqseries/weaponsets/rigws'))  # RSQ_UBQSeries weaponsets/rigws
os.environ['WS_IWAD'] = '/mnt/user-data/uploads/DOOMWork/doom2.wad'
os.environ['WS_RUNS'] = '/tmp/ldruns'
import rig
W = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'pk3') + '/'
LD = '/mnt/user-data/uploads/__CurrentRotationDONOTDELETE/0.99-LegenDoom_3.0.pk3'
BD = '/mnt/user-data/uploads/DOOMWork/1.00_brutal22test6.pk3'
XM = [W + f for f in sorted(os.listdir(W)) if f[:2] in ('04', '05', '06', '07')]
def order(build, ld=True, extra=()):
    return ([LD] if ld else []) + [BD, W + '02_BD22_VoxelPack.pk3', build] + XM + list(extra)
name, build, ld, script, secs = sys.argv[1], sys.argv[2], sys.argv[3] == '1', sys.argv[4], int(sys.argv[5])
extra = sys.argv[6].split(',') if len(sys.argv) > 6 and sys.argv[6] else []
t = rig.run(name, order(build, ld, extra), script, secs)
print(len(t))
