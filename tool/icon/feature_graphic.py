"""Draws the Google Play feature graphics (1024 x 500) in English and
Arabic: the icon, the name and a line on what the app does, on the app's
teal. Run: python3 tool/icon/feature_graphic.py (needs Pillow with raqm)."""
import os
from PIL import Image, ImageDraw, ImageFont

root = os.path.join(os.path.dirname(__file__), '..', '..')
icon = Image.open(os.path.join(root, 'assets/icon/icon.png')).resize((300, 300), Image.LANCZOS)
cairo = os.path.join(root, 'assets/fonts/Cairo.ttf')
lalezar = os.path.join(root, 'assets/fonts/Lalezar-Regular.ttf')
texts = {
    'en': ('Quantum Pet Shop', 'Pets · Grooming · Vet · Boarding', 'Free · Offline · Arabic and English'),
    'ar': ('كوانتم لمتاجر الحيوانات', 'الحيوانات · التجميل · العيادة · الإيواء', 'مجاني · بدون إنترنت · عربي وإنجليزي'),
}
for lang, (name, line1, line2) in texts.items():
    w, h = 1024, 500
    im = Image.new('RGBA', (w, h))
    px = im.load()
    for y in range(h):
        for x in range(w):
            t = (x / w + y / h) / 2
            px[x, y] = (int(0 + 38 * t), int(105 + 61 * t), int(95 + 59 * t), 255)
    glow = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    g = ImageDraw.Draw(glow)
    for (cx, cy, r, a) in [(90, 80, 70, 30), (950, 430, 110, 24), (820, 60, 40, 30)]:
        g.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 255, 255, a))
    im.alpha_composite(glow)
    d = ImageDraw.Draw(im)
    rtl = lang == 'ar'
    ix = w - 300 - 60 if rtl else 60
    im.alpha_composite(icon, (ix, 100))
    kw = dict(direction='rtl', language='ar') if rtl else {}
    big = ImageFont.truetype(lalezar, 66 if rtl else 70)
    mid = ImageFont.truetype(cairo, 30)
    small = ImageFont.truetype(cairo, 24)
    x0, x1 = (40, w - 400) if rtl else (400, w - 40)
    for (txt, font, y, fill) in [(name, big, 135, (255, 255, 255)), (line1, mid, 245, (255, 236, 179)), (line2, small, 305, (224, 242, 241))]:
        tw = d.textlength(txt, font=font, **kw)
        x = x1 - tw if rtl else x0
        d.text((x, y), txt, font=font, fill=fill, **kw)
    im.convert('RGB').save(os.path.join(root, f'store/play/feature-graphic-{lang}.png'), optimize=True)
print('feature graphics written')
