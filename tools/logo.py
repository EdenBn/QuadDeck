"""QuadDeck logo and EdgeTX model image (192x114). Run: python tools_logo.py"""
from PIL import Image, ImageDraw, ImageFont
S = 4                                              # draw at 4x, then downscale (smooth edges)
BG, SURF, RULE, ACC, INK, TXT, MUT = (28, 28, 28), (46, 46, 46), (66, 66, 66), (243, 191, 45), (28, 28, 28), (235, 235, 235), (168, 168, 168)
F = 'C:/Windows/Fonts/segoeuib.ttf'

def mark(d, x, y, s):
    """yellow rounded tile, dark launch chevron with a stick dot (the stick leaves centre, the quad goes)"""
    d.rounded_rectangle([x, y, x + s, y + s], radius=s * 0.24, fill=ACC)
    w = s * 0.11
    cx, cy = x + s * 0.5, y + s * 0.56
    d.line([(cx - s * 0.24, cy + s * 0.12), (cx, cy - s * 0.14), (cx + s * 0.24, cy + s * 0.12)], fill=INK, width=int(w), joint='curve')
    d.line([(cx - s * 0.24, cy + s * 0.30), (cx, cy + s * 0.04), (cx + s * 0.24, cy + s * 0.30)], fill=INK, width=int(w * 0.7), joint='curve')
    r = s * 0.07
    d.ellipse([cx - r, y + s * 0.13 - r, cx + r, y + s * 0.13 + r], fill=INK)

def model_image():
    W, H = 192 * S, 114 * S
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, W - 1, H - 1], radius=10 * S, fill=BG, outline=RULE, width=S)
    mark(d, 14 * S, 22 * S, 44 * S)
    d.text((68 * S, 26 * S), 'Quad', font=ImageFont.truetype(F, 22 * S), fill=TXT)
    d.text((68 * S, 50 * S), 'Deck', font=ImageFont.truetype(F, 22 * S), fill=ACC)
    d.text((14 * S, 86 * S), 'one model for every quad', font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf', 10.5 * S), fill=MUT)
    return im.resize((192, 114), Image.LANCZOS)

def logo(size):
    im = Image.new('RGBA', (size * S, size * S), (0, 0, 0, 0))
    mark(ImageDraw.Draw(im), 0, 0, size * S - 1)
    return im.resize((size, size), Image.LANCZOS)

model_image().save('src/IMAGES/quaddeck.png')
logo(256).save('docs/logo.png')
logo(80).save('src/WIDGETS/QuadDeck/img/logo_80.png')   # the site and videos
logo(112).save('src/WIDGETS/QuadDeck/img/logo_112.png')   # the widget's hold-to-open cover: the logo is what you press
print('ok')
