"""Regenerate platform icons from the Finora mark."""
import json
from pathlib import Path
from xml.etree import ElementTree

from PIL import Image, ImageColor, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ANDROID = ROOT / 'android' / 'app' / 'src' / 'main' / 'res'
DESKTOP = ROOT / 'windows' / 'runner' / 'resources'
SVG = '{http://www.w3.org/2000/svg}'
CANVAS = 108
SIZE = 1024

artwork = ElementTree.parse(ROOT / 'assets' / 'brand' / 'finora-mark.svg').getroot()
mark = artwork.find(f'{SVG}polygon')
points = mark.attrib['points'].split()
ink = mark.attrib['fill']
top, bottom = [
    stop.attrib['stop-color'] for stop in artwork.iter(f'{SVG}stop')
]
radius = int(artwork.find(f'{SVG}rect').attrib['rx'])

background = Image.new('RGBA', (SIZE, SIZE))
pixels = background.load()
channels = list(zip(ImageColor.getrgb(top), ImageColor.getrgb(bottom)))
for y in range(SIZE):
    for x in range(SIZE):
        amount = (x + y) / (2 * (SIZE - 1))
        pixels[x, y] = (
            *(round(first + (last - first) * amount) for first, last in channels),
            255,
        )

mask = Image.new('L', background.size)
ImageDraw.Draw(mask).rounded_rectangle(
    (0, 0, SIZE - 1, SIZE - 1), radius=radius * SIZE / CANVAS, fill=255,
)
background.putalpha(mask)
ImageDraw.Draw(background).polygon(
    [tuple(int(value) * SIZE / CANVAS for value in point.split(','))
     for point in points],
    fill=ink,
)

for density, size in (('mdpi', 48), ('hdpi', 72), ('xhdpi', 96),
                      ('xxhdpi', 144), ('xxxhdpi', 192)):
    target = ANDROID / f'mipmap-{density}' / 'ic_launcher.png'
    target.parent.mkdir(parents=True, exist_ok=True)
    background.resize((size, size), Image.Resampling.LANCZOS).save(target)

desktop_sizes = [(size, size) for size in (16, 24, 32, 48, 64, 128, 256)]
DESKTOP.mkdir(parents=True, exist_ok=True)
background.save(DESKTOP / 'app_icon.ico', sizes=desktop_sizes)

for platform, source in (('ios', background.convert('RGB')), ('macos', background)):
    iconset = ROOT / platform / 'Runner' / 'Assets.xcassets' / 'AppIcon.appiconset'
    if not iconset.is_dir():
        continue
    images = json.loads((iconset / 'Contents.json').read_text(encoding='utf-8'))
    for icon in images['images']:
        if 'filename' in icon:
            scale = int(icon.get('scale', '1x').removesuffix('x'))
            size = int(float(icon['size'].split('x')[0]) * scale)
            icon_image = source.resize((size, size), Image.Resampling.LANCZOS)
            icon_image.quantize(
                colors=256, method=Image.Quantize.FASTOCTREE
            ).save(iconset / icon['filename'], optimize=True)

drawable = ANDROID / 'drawable'
drawable.mkdir(parents=True, exist_ok=True)
(drawable / 'ic_launcher_background.xml').write_text(f'''\
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <gradient android:angle="315" android:startColor="{top}" android:endColor="{bottom}" />
</shape>
''', encoding='utf-8')
(drawable / 'ic_launcher_foreground.xml').write_text(f'''\
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="{CANVAS}dp" android:height="{CANVAS}dp"
    android:viewportWidth="{CANVAS}" android:viewportHeight="{CANVAS}">
    <path android:fillColor="{ink}" android:pathData="M{'L'.join(points)}Z" />
</vector>
''', encoding='utf-8')
