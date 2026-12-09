"""Draws the widget's small icons (the EdgeTX font has no ✕ ▲ ● ✓ › →). Run: python tools_icons.py"""
from PIL import Image, ImageDraw
import pathlib
OUT = pathlib.Path(__file__).parent / 'src/WIDGETS/TXLauncher/img/i'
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
    im.resize((size, size), Image.LANCZOS).save(OUT / f'{name}_{c}_{size}.png')

NEED = [('x', 22, 'w'), ('tri', 22, 'd'), ('dot', 22, 'k'), ('tri', 14, 'o'), ('tri', 14, 'r'), ('tri', 14, 'd'),
        ('check', 14, 'w'), ('check', 14, 'g'), ('q', 14, 'o'), ('chev', 14, 'w'), ('chev', 14, 'd'),
        ('wifi', 14, 'm'), ('wifi', 14, 'o'), ('arrow', 14, 'm'), ('arrow', 14, 'a'), ('x', 14, 'w')]
for args in NEED:
    icon(*args)
print(len(NEED), 'icons')
