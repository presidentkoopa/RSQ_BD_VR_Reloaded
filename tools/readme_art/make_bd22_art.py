#!/usr/bin/env python3
# make_bd22_art.py: the README's own art for BD22 VR Reloaded, drawn with arcade.py (the series' README kit).
#   python3 tools/readme_art/make_bd22_art.py            (from the repo root)
# Writes renders/readme/:
#   title_3043.gif   the title, in the REMA lettering (orange, like the old title.gif it replaces)
#   h2_whats-new.gif, h2_under-the-hood.gif  two headings (lime, like the other h2 headings)
#   armoury.png      the roster card: the 31 tiles of renders/2.0_every_weapon_in_hand.png (the 2.0 rig sheet: every
#                    weapon held, QuestZDoom 17.3 desktop rig, not a headset shot), framed by what each one does.
# Nothing here comes from Brutal Doom's or anyone's pk3: the tiles are our own rig render, the rest is drawn.
import os, sys
from PIL import Image, ImageDraw
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import arcade as A

ROOT = os.path.dirname(os.path.dirname(HERE)); OUT = os.path.join(ROOT, 'renders', 'readme')
SHEET = os.path.join(ROOT, 'renders', '2.0_every_weapon_in_hand.png')

# The sheet: 6 tiles a row, 320 px wide, the picture 320 tall from y = 46, a row every 338 px, alphabetical by class.
CLASSES = ['AssaultShotgun', 'BFG10k', 'BIG_FUCKING_GUN', 'BrutalAxe', 'BrutalPistol', 'BrutalRevolver',
           'BrutalSMG', 'Chain_saw', 'Devastator', 'DSweap', 'FlameCannon', 'Flamethrower2',
           'GrenadeLauncher', 'HandGrenades', 'HellishMissileLauncher', 'IncendiaryLauncher', 'Machinegun', 'Melee_Attacks',
           'MG42', 'Minigun', 'MP40', 'NukeLauncher', 'Plasma_Gun', 'Railgun',
           'Revolver', 'Rifle', 'Rocket_Launcher', 'Shot_Gun', 'Sniper', 'SSG', 'Unmaker']
# What the player calls them (src/zscript/rsq/roster.zs: BrutalRevolver is the Silvergun, Revolver the Shotvolver;
# rsq/recoil.zs: Sniper is the Ruger; rsld/data.zs: BIG_FUCKING_GUN is the BFG 9000, DSweap the Dragonslayer).
NAME = {'AssaultShotgun': 'Assault Shotgun', 'BFG10k': 'BFG 10k', 'BIG_FUCKING_GUN': 'BFG 9000', 'BrutalAxe': 'Axe',
        'BrutalPistol': 'Pistol', 'BrutalRevolver': 'Silvergun', 'BrutalSMG': 'SMG', 'Chain_saw': 'Chainsaw',
        'DSweap': 'Dragonslayer', 'FlameCannon': 'Flame Cannon', 'Flamethrower2': 'Flamethrower',
        'GrenadeLauncher': 'Grenade Launcher', 'HandGrenades': 'Grenade', 'HellishMissileLauncher': 'Hellish Launcher',
        'IncendiaryLauncher': 'Incendiary', 'Melee_Attacks': 'Fists', 'NukeLauncher': 'Nuke Launcher',
        'Plasma_Gun': 'Plasma Gun', 'Revolver': 'Shotvolver', 'Rocket_Launcher': 'Rocket Launcher',
        'Shot_Gun': 'Shotgun', 'Sniper': 'Ruger', 'SSG': 'Super Shotgun'}
# The README's reload table (23 guns), the hands-on melee, and the rest.
HAND = ['Rifle', 'BrutalPistol', 'BrutalSMG', 'MP40', 'AssaultShotgun', 'Sniper', 'Railgun', 'Plasma_Gun',
        'Rocket_Launcher', 'MG42', 'Machinegun', 'Minigun', 'Flamethrower2', 'Unmaker', 'Devastator',
        'HellishMissileLauncher', 'IncendiaryLauncher', 'NukeLauncher', 'SSG', 'GrenadeLauncher', 'Revolver',
        'BrutalRevolver', 'Shot_Gun']
MELEE = ['BrutalAxe', 'DSweap', 'Chain_saw', 'Melee_Attacks', 'HandGrenades']
REST = ['BIG_FUCKING_GUN', 'BFG10k', 'FlameCannon']
GOLD, RED, TEAL = (255, 196, 70), (235, 70, 60), (60, 200, 210)
BG, PANEL = (14, 12, 16), (26, 22, 28)

def tile(sheet, cls, size):
    i = CLASSES.index(cls); c, r = i % 6, i // 6
    x, y = c * 320, 46 + r * 338
    return sheet.crop((x + 30, y + 40, x + 290, y + 300)).resize((size, size), Image.LANCZOS)

def armoury():
    sheet = Image.open(SHEET).convert('RGB')
    T, G, COLS, M = 132, 10, 8, 24                      # tile, gap, columns, margin
    order = [(c, GOLD) for c in HAND] + [(c, RED) for c in MELEE] + [(c, TEAL) for c in REST]
    rows = (len(order) + 1 + COLS - 1) // COLS
    head = A.rema_text('THE ARMOURY', 'orange', cell=3)
    W = M * 2 + COLS * T + (COLS - 1) * G
    top = M + head.height + 14; lab = 20
    H = top + rows * (T + lab + G) + 64
    im = Image.new('RGBA', (W, H), BG + (255,))
    A.frame_box(im, (0, 0, W - 1, H - 1), (90, 60, 30), w=3)
    im.alpha_composite(head, ((W - head.width) // 2, M))
    for k, (cls, col) in enumerate(order):
        c, r = k % COLS, k // COLS
        x, y = M + c * (T + G), top + r * (T + lab + G)
        A.frame_box(im, (x - 3, y - 3, x + T + 2, y + T + 2), col, w=3)
        im.paste(tile(sheet, cls, T), (x, y))
        A.small(im, (x + T // 2, y + T + 9), NAME.get(cls, cls), A.mix(col, (255, 255, 255), 0.35), cell=1, anchor='m', shadow=(0, 0, 0))
    # the 32nd cell: the count
    k = len(order); c, r = k % COLS, k // COLS; x, y = M + c * (T + G), top + r * (T + lab + G)
    A.frame_box(im, (x - 3, y - 3, x + T + 2, y + T + 2), (90, 60, 30), w=3, fill=PANEL)
    n = A.rema_text('31', 'gold', cell=4); im.alpha_composite(n, (x + (T - n.width) // 2, y + 18))
    A.small(im, (x + T // 2, y + T - 30), 'in hand', (230, 220, 200), cell=2, anchor='m')
    # the key
    ky = H - 50; x = M
    for col, txt in ((GOLD, '23 reload by hand'), (RED, 'blades, fists, grenade'), (TEAL, 'BFGs and the Flame Cannon')):
        A.frame_box(im, (x, ky, x + 14, ky + 14), col, w=3); x += 22
        x += A.small(im, (x, ky + 8), txt, (230, 220, 200), cell=2) + 26
    A.small(im, (W - M, ky + 8), '2.0 rig render, desktop, not a headset', (150, 140, 130), cell=1, anchor='r')
    im.convert('RGB').save(os.path.join(OUT, 'armoury.png'), optimize=True)

def title():
    fr = A.rema_frames('BD22 VR RELOADED', 'orange', cell=3, stretch=False)
    A.save_gif(fr, A.DURS, os.path.join(OUT, 'title_3043.gif'))

def heading():
    for text, name in (("WHAT'S NEW", 'h2_whats-new.gif'), ('UNDER THE HOOD', 'h2_under-the-hood.gif')):
        A.save_gif(A.rema_frames(text, 'lime', cell=3), A.DURS, os.path.join(OUT, name))

if __name__ == '__main__':
    title(); heading(); armoury()
    for f in ('title_3043.gif', 'h2_whats-new.gif', 'h2_under-the-hood.gif', 'armoury.png'):
        p = os.path.join(OUT, f); print(f, Image.open(p).size, os.path.getsize(p))
