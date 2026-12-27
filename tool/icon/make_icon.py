"""Draws the Quantum Pet Shop icon: a white paw print on a teal gradient,
with an orange heart in the paw's pad and a small house roof above, as
assets/icon/icon.png (full icon), icon_bg.png and icon_fg.png (Android
adaptive layers). Run: python3 tool/icon/make_icon.py (needs Pillow)."""
import math
from PIL import Image, ImageDraw, ImageFilter

S = 1024
SS = 4  # supersampling
TEAL_TOP = (0, 121, 107)
TEAL_BOTTOM = (38, 166, 154)
ORANGE = (255, 143, 0)
WHITE = (255, 255, 255)


def gradient(size):
    w = h = size
    im = Image.new('RGB', (w, h))
    px = im.load()
    for y in range(h):
        for x in range(w):
            t = (x + y) / (2 * (w - 1))
            px[x, y] = tuple(int(a + (b - a) * t) for a, b in zip(TEAL_TOP, TEAL_BOTTOM))
    return im


def ellipse(d, cx, cy, rx, ry, angle, fill):
    # A rotated ellipse as a polygon.
    pts = []
    for i in range(120):
        a = 2 * math.pi * i / 120
        x, y = rx * math.cos(a), ry * math.sin(a)
        c, s = math.cos(angle), math.sin(angle)
        pts.append((cx + x * c - y * s, cy + x * s + y * c))
    d.polygon(pts, fill=fill)


def heart(d, cx, cy, r, fill):
    pts = []
    for i in range(200):
        t = 2 * math.pi * i / 200
        x = 16 * math.sin(t) ** 3
        y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
        pts.append((cx + x * r / 16, cy + y * r / 16))
    d.polygon(pts, fill=fill)


def paw(size, scale=1.0, shadow=True):
    """The paw, heart and roof on a transparent layer."""
    n = size * SS
    layer = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    k = n / 1024 * scale
    o = n / 2 * (1 - scale)
    P = lambda x, y: (o + x * k, o + y * k)
    # Roof over the paw: the shop's shelter.
    roof = [P(512, 110), P(860, 380), P(800, 380), P(512, 165), P(224, 380), P(164, 380)]
    d.polygon(roof, fill=ORANGE)
    # Pad.
    cx, cy = P(512, 650)
    ellipse(d, cx, cy, 190 * k, 160 * k, 0, WHITE)
    # Toes.
    for (x, y, rx, ry, a) in [(330, 470, 62, 80, -0.45), (440, 395, 66, 86, -0.15), (584, 395, 66, 86, 0.15), (694, 470, 62, 80, 0.45)]:
        tx, ty = P(x, y)
        ellipse(d, tx, ty, rx * k, ry * k, a, WHITE)
    # Heart in the pad.
    hx, hy = P(512, 665)
    heart(d, hx, hy, 92 * k, ORANGE)
    layer = layer.resize((size, size), Image.LANCZOS)
    if not shadow:
        return layer
    sh = Image.new('RGBA', layer.size, (0, 0, 0, 0))
    sh.paste((0, 60, 50, 90), mask=layer.split()[3])
    sh = sh.filter(ImageFilter.GaussianBlur(size / 90))
    out = Image.new('RGBA', layer.size, (0, 0, 0, 0))
    out.alpha_composite(sh, (int(size / 170), int(size / 110)))
    out.alpha_composite(layer)
    return out


def rounded(im, radius):
    mask = Image.new('L', (im.width * SS, im.height * SS), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, mask.width - 1, mask.height - 1], radius * SS, fill=255)
    mask = mask.resize(im.size, Image.LANCZOS)
    out = Image.new('RGBA', im.size, (0, 0, 0, 0))
    out.paste(im, mask=mask)
    return out


if __name__ == '__main__':
    import os
    here = os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'icon')
    bg = gradient(S).convert('RGBA')
    # A soft light circle behind the paw.
    glow = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([140, 140, 884, 884], fill=(255, 255, 255, 28))
    bg.alpha_composite(glow)
    full = bg.copy()
    full.alpha_composite(paw(S, 0.86))
    rounded(full, 220).save(os.path.join(here, 'icon.png'))
    bg.save(os.path.join(here, 'icon_bg.png'))
    # Adaptive icons keep the art inside the middle 66%.
    paw(S, 0.68).save(os.path.join(here, 'icon_fg.png'))
    print('icons written')
