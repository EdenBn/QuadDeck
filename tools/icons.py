"""Draws the widget's small icons (the EdgeTX font has no ✕ ▲ ● ✓ › →). Run: python tools_icons.py"""
from PIL import Image, ImageDraw
import pathlib
OUT = pathlib.Path(__file__).parent / 'src/WIDGETS/QuadDeck/img/i'
COL = {'w': (255, 255, 255), 'd': (28, 28, 28), 'o': (255, 140, 26), 'g': (46, 180, 90), 'm': (168, 168, 168),
       'r': (255, 122, 138), 'a': (243, 191, 45), 'k': (13, 36, 22)}
S = 8  # draw at 8x, then downscale (anti-aliasing)

def icon(name, size, c):
    n = size * S
    im = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    col = COL[c] + (255,)
    w = max(S * 2, int(n * 0.14))
    if name == 'x':
        p = n * 0.2; d.line([(p, p), (n - p, n - p)], col, w); d.line([(n - p, p), (p, n - p)], col, w)
    elif name == 'tri':
        d.polygon([(n / 2, n * 0.08), (n * 0.96, n * 0.9), (n * 0.04, n * 0.9)], col)
    elif name == 'dot':
        p = n * 0.22; d.ellipse([p, p, n - p, n - p], col)
    elif name == 'check':
        d.line([(n * 0.15, n * 0.52), (n * 0.4, n * 0.78), (n * 0.86, n * 0.22)], col, w, joint='curve')
    elif name == 'chev':
        d.line([(n * 0.35, n * 0.2), (n * 0.68, n * 0.5), (n * 0.35, n * 0.8)], col, w, joint='curve')
    elif name == 'chevd':                            # a choice that opens a list (a page is 'chev')
        d.line([(n * 0.2, n * 0.35), (n * 0.5, n * 0.68), (n * 0.8, n * 0.35)], col, w, joint='curve')
    elif name == 'arrow':
        d.line([(n * 0.12, n / 2), (n * 0.85, n / 2)], col, w)
        d.line([(n * 0.55, n * 0.25), (n * 0.85, n / 2), (n * 0.55, n * 0.75)], col, w, joint='curve')
    elif name == 'q':
        d.ellipse([n * 0.06, n * 0.06, n * 0.94, n * 0.94], outline=col, width=w)
        d.text((n * 0.36, n * 0.18), '?', fill=col, font_size=n * 0.6)
    elif name == 'wifi':
        cx, cy = n / 2, n * 0.86
        for r in (0.78, 0.52):
            d.arc([cx - n * r, cy - n * r, cx + n * r, cy + n * r], 225, 315, col, w)
        d.ellipse([cx - w, cy - w * 2, cx + w, cy], col)
    elif name in ('cw', 'ccw'):                    # two-blade prop + an arrow round it, the way it turns
        import math
        cx = cy = n / 2
        blade = Image.new('RGBA', (n, n), (0, 0, 0, 0))
        ImageDraw.Draw(blade).ellipse([cx - n * 0.30, cy - n * 0.07, cx + n * 0.30, cy + n * 0.07], col)
        im.alpha_composite(blade.rotate(-30, center=(cx, cy)))
        d.ellipse([cx - n * 0.07, cy - n * 0.07, cx + n * 0.07, cy + n * 0.07], col)
        r, a0, a1 = n * 0.42, -70, 190                # PIL angles run clockwise from 3 o'clock
        d.arc([cx - r, cy - r, cx + r, cy + r], a0, a1, col, max(S * 2, int(n * 0.08)))
        t = math.radians(a1); ex, ey = cx + r * math.cos(t), cy + r * math.sin(t)
        tx, ty = -math.sin(t), math.cos(t)            # clockwise tangent
        nx, ny = math.cos(t), math.sin(t)
        h = n * 0.16
        d.polygon([(ex + tx * h, ey + ty * h), (ex - nx * h * 0.7, ey - ny * h * 0.7), (ex + nx * h * 0.7, ey + ny * h * 0.7)], col)
        if name == 'ccw': im = im.transpose(Image.FLIP_LEFT_RIGHT)
    im.resize((size, size), Image.LANCZOS).save(OUT / f'{name}_{c}_{size}.png')

NEED = [('x', 22, 'w'), ('tri', 22, 'd'), ('dot', 22, 'k'), ('tri', 14, 'o'), ('tri', 14, 'r'), ('tri', 14, 'd'),
        ('check', 14, 'w'), ('check', 14, 'g'), ('q', 14, 'o'), ('chev', 14, 'w'), ('chev', 14, 'd'), ('chevd', 14, 'w'),
        ('wifi', 14, 'm'), ('wifi', 14, 'o'), ('arrow', 14, 'm'), ('arrow', 14, 'a'), ('x', 14, 'w'), ('cw', 36, 'd'), ('ccw', 36, 'd')]
for args in NEED:
    icon(*args)
print(len(NEED), 'icons')

# TXled choices: the two rings and SW1-SW6 as the engine lights them (tools/lt_icons.lua), 72 x 24
import math, subprocess
LT = pathlib.Path(__file__).parent / 'src/WIDGETS/QuadDeck/img/lt'
LUA = r'C:/Users/Eden/AppData/Local/Programs/Lua/bin/lua.exe'
def ring_icons():
    out = subprocess.run([LUA, 'tools/lt_icons.lua'], capture_output=True, text=True, cwd=pathlib.Path(__file__).parent, check=True).stdout
    for line in out.strip().splitlines():
        name, *cols = line.split()
        led = [tuple(int(v) for v in c.split(',')) for c in cols]
        W, H = 72 * S, 24 * S
        im = Image.new('RGBA', (W, H), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
        def dot(x, y, c, r):
            m = max(c)
            col = (60, 60, 60, 255) if m < 8 else tuple(min(255, int(v * 255 / m)) for v in c) + (int(110 + 145 * min(1, m / 160)),)
            d.ellipse([x - r, y - r, x + r, y + r], col)
        for cx, first, start in ((12, 10, 10), (60, 0, 190)):    # left ring ids 10-19 from 10 deg, right 0-9 from 190, clockwise
            for k in range(10):
                a = math.radians(start - k * 36)
                dot((cx + 9 * math.cos(a)) * S, (12 - 9 * math.sin(a)) * S, led[first + k], 2.3 * S)
        for j in range(6):
            dot((26 + j * 4) * S, 12 * S, led[20 + j], 1.6 * S)
        im.resize((72, 24), Image.LANCZOS).save(LT / f'{name}.png')
    print('ring icons')
ring_icons()
