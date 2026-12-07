"""BD22 VR's own legendary effects (zscript/rsld/new_*.zs): their particle and marker sprites, drawn here in code.

    python3 -I tools/rsld3/make_sprites.py            -> src/sprites/rsld3/*.png

Soft round glows, pre-coloured (a textured particle is drawn in its texture's own colours), with a grAb chunk so the
weak-spot marker sprite is centred on its actor. Re-run after changing a colour; the PNGs are committed."""
import os, struct, zlib
from PIL import Image, PngImagePlugin

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), 'src', 'sprites', 'rsld3')

def glow(size, rgb, core=0.35, power=1.6, hot=(255, 255, 255)):
    im = Image.new('RGBA', (size, size))
    c = (size - 1) / 2.0
    for y in range(size):
        for x in range(size):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5 / (size / 2.0)
            if d >= 1:
                im.putpixel((x, y), (0, 0, 0, 0)); continue
            a = (1 - d) ** power
            w = max(0.0, 1 - d / core) if core > 0 else 0	# a white-hot core
            col = tuple(int(rgb[i] * (1 - w) + hot[i] * w) for i in range(3))
            im.putpixel((x, y), col + (int(255 * min(1, a * 1.3)),))
    return im

def ring(size, rgb, width=0.22):
    im = Image.new('RGBA', (size, size))
    c = (size - 1) / 2.0
    for y in range(size):
        for x in range(size):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5 / (size / 2.0)
            a = max(0.0, 1 - abs(d - 0.72) / width)
            im.putpixel((x, y), rgb + (int(255 * a ** 1.5),))
    return im

def save(im, name):
    info = PngImagePlugin.PngInfo()
    info.add(b'grAb', struct.pack('>ii', im.size[0] // 2, im.size[1] // 2))	# ZDoom's sprite offset chunk: centred
    im.save(os.path.join(OUT, name + '.png'), pnginfo=info, optimize=True)

os.makedirs(OUT, exist_ok=True)
save(glow(16, (90, 200, 255), core=0.45), 'R3PCA0')		# Conducting: electric cyan
save(glow(20, (60, 255, 200), core=0.35), 'R3SHA0')		# Harvesting: a soul shard, teal
save(glow(16, (255, 200, 60), core=0.4), 'R3PGA0')		# Exposing / Deflecting sparks: gold
save(glow(16, (170, 90, 255), core=0.25), 'R3PVA0')		# Dilating: violet
save(glow(16, (255, 255, 255), core=0.6), 'R3PWA0')		# white flash
# the weak spot: a gold glow with a ring, two frames (it pulses)
for f, (s, rr) in enumerate([(1.0, 0.72), (0.8, 0.6)]):
    g = glow(24, (255, 190, 40), core=0.35 * s)
    r = ring(24, (255, 230, 120), width=0.16)
    save(Image.alpha_composite(g, r), 'R3WS' + 'AB'[f] + '0')
# Flipping's coin: a gold disc face-on (A) and nearly edge-on (B); it spins by swapping them
def coin(w, h):
    im = Image.new('RGBA', (16, 16)); c = 7.5
    for y in range(16):
        for x in range(16):
            dx, dy = (x - c) / (w / 2.0), (y - c) / (h / 2.0)
            d = (dx * dx + dy * dy) ** 0.5
            if d > 1: continue
            rim = d > 0.72
            col = (255, 235, 140) if rim else (235, 180, 40)
            if not rim and (x + y) % 5 == 0: col = (255, 250, 210)	# a glint
            im.putpixel((x, y), col + (255,))
    return im
save(coin(14, 14), 'R3CNA0')
save(coin(14, 4), 'R3CNB0')
print('sprites in', OUT, sorted(os.listdir(OUT)))
