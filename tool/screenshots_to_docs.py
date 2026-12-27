"""Puts the screenshots where the website and the store listing use them.

    python3 tool/screenshots_to_docs.py screenshots

screenshots/en_01_home.png (emulator) or phone_en_01_home.png (rendered by
tool/screenshots/shots_test.dart) becomes docs/screenshots/en-home.png, a
small JPEG in docs/screenshots/small/ and store/play/en/01.png (1080 x 2160,
cut from the bottom). windows_en_01_home.png becomes
docs/screenshots/en-win-home.png for the website only. The website's list of
available pictures (AVAIL in docs/index.html) is updated.
"""
import json
import os
import re
import sys

from PIL import Image

src = sys.argv[1] if len(sys.argv) > 1 else 'screenshots'
shots = []
for f in sorted(os.listdir(src)):
    m = re.fullmatch(r'(?:(phone|windows)_)?(en|ar)_(\d+)_(\w+)\.png', f)
    if m:
        shots.append((m.group(2), int(m.group(3)), m.group(4), os.path.join(src, f), m.group(1) == 'windows'))
if not shots:
    sys.exit('no screenshots in ' + src)

os.makedirs('docs/screenshots/small', exist_ok=True)
for f in os.listdir('docs/screenshots'):
    if f.endswith('.png'):
        os.remove(os.path.join('docs/screenshots', f))
for f in os.listdir('docs/screenshots/small'):
    os.remove(os.path.join('docs/screenshots/small', f))
for lang in {s[0] for s in shots}:
    os.makedirs(f'store/play/{lang}', exist_ok=True)
    for old in os.listdir(f'store/play/{lang}'):
        os.remove(f'store/play/{lang}/{old}')

avail = []
for lang, n, name, path, win in shots:
    im = Image.open(path).convert('RGB')
    key = f'{lang}-win-{name}' if win else f'{lang}-{name}'
    im.save(f'docs/screenshots/{key}.png', optimize=True)
    w, h = im.size
    small = 720 if win else 360
    im.resize((small, round(h * small / w)), Image.LANCZOS).save(f'docs/screenshots/small/{key}.jpg', quality=82)
    avail.append(key)
    if win:
        continue
    # Google Play allows at most 2:1, so tall phone shots lose their bottom.
    store = im.resize((1080, round(h * 1080 / w)), Image.LANCZOS)
    if store.height > 2160:
        store = store.crop((0, 0, 1080, 2160))
    store.save(f'store/play/{lang}/{n:02d}.png', optimize=True)

page = open('docs/index.html', encoding='utf-8').read()
page = re.sub(r'const AVAIL = \[.*?\];', 'const AVAIL = ' + json.dumps(sorted(avail), ensure_ascii=False) + ';', page, count=1)
open('docs/index.html', 'w', encoding='utf-8').write(page)
print(len(avail), 'screenshots:', ', '.join(avail))
