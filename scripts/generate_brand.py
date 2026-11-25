"""Regenerate the Android and Windows icons from the GlassLedger brand colors."""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ANDROID = ROOT / 'android' / 'app' / 'src' / 'main' / 'res'
DESKTOP = ROOT / 'windows' / 'runner' / 'resources'
SIZE = 1024
asset = Image.new('RGBA', (SIZE, SIZE))
background = Image.new('RGBA', (SIZE, SIZE))
background_pixels = background.load()
for y in range(SIZE):
    for x in range(SIZE):
        amount = (x + y) / (2 * (SIZE - 1))
        color = tuple(round(first + (last - first) * amount)
                      for first, last in zip((32, 37, 66), (11, 16, 32)))
        background_pixels[x, y] = (*color, 255)
outline = Image.new('L', (SIZE, SIZE))
ImageDraw.Draw(outline).rounded_rectangle((20, 20, 1003, 1003), radius=216, fill=255)
asset.paste(background, (0, 0), outline)
drawing = ImageDraw.Draw(asset, 'RGBA')
drawing.rounded_rectangle((26, 26, 997, 997), radius=211, outline=(139, 131, 237, 150), width=10)
drawing.polygon([(212, 587), (287, 527), (512, 677), (737, 527), (812, 587), (512, 792)],
                fill=(108, 103, 190, 255))
drawing.polygon([(212, 467), (512, 262), (812, 467), (512, 672)], fill=(184, 173, 255, 255))
drawing.polygon([(212, 467), (512, 262), (812, 467), (512, 601)], fill=(212, 202, 255, 255))

for density, size in (('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)):
    target = ANDROID / f'mipmap-{density}' / 'ic_launcher.png'
    target.parent.mkdir(parents=True, exist_ok=True)
    asset.resize((size, size), Image.Resampling.LANCZOS).save(target)
DESKTOP.mkdir(parents=True, exist_ok=True)
asset.resize((256, 256), Image.Resampling.LANCZOS).save(
    DESKTOP / 'app_icon.ico', sizes=[(size, size) for size in (16, 24, 32, 48, 64, 128, 256)])

