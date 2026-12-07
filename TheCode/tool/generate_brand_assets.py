"""Generate Tarteeb's vector and raster brand assets. Requires Pillow.

Run from any directory: python tool/generate_brand_assets.py
Geometry lives here; no network, fonts, downloaded artwork or image models.
"""
import json
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
TEAL, INK, MINT = '#22665A', '#F5FAF7', '#BDEBDD'
# A checked first row and two ordered rows, inside adaptive-icon safe bounds.
CHECK = [(27, 36), (31, 32), (36, 37), (43, 28), (47, 32), (36, 45)]
BARS = [(51, 33, 79, 40), (51, 51, 79, 58), (51, 69, 69, 76)]
DOTS = [(31, 51, 39, 59), (31, 69, 39, 77)]


def write(path, content):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding='utf-8')


def raster(path, size, background=True, rounded_background=False):
    scale = size * 4 / 108
    image = Image.new('RGBA', (size * 4, size * 4), TEAL if background and not rounded_background else (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    if rounded_background:
        draw.rounded_rectangle((0, 0, size * 4, size * 4), radius=24 * scale, fill=TEAL)
    draw.polygon([(x * scale, y * scale) for x, y in CHECK], fill=MINT)
    for rect in BARS:
        draw.rounded_rectangle(tuple(v * scale for v in rect), radius=3.5 * scale, fill=INK)
    for rect in DOTS:
        draw.rounded_rectangle(tuple(v * scale for v in rect), radius=2 * scale, fill=MINT)
    image = image.resize((size, size), Image.Resampling.LANCZOS)
    if background and not rounded_background:
        image = image.convert('RGB')  # iOS store icons must be opaque.
    destination = ROOT / path
    destination.parent.mkdir(parents=True, exist_ok=True)
    image.save(destination)


def rounded_path(rect, radius):
    x, y, right, bottom = rect
    r = radius
    return (f'M{x+r},{y} H{right-r} Q{right},{y} {right},{y+r} '
            f'V{bottom-r} Q{right},{bottom} {right-r},{bottom} '
            f'H{x+r} Q{x},{bottom} {x},{bottom-r} V{y+r} Q{x},{y} {x+r},{y} Z')


paths = [(MINT, 'M' + ' L'.join(f'{x},{y}' for x, y in CHECK) + ' Z')]
paths += [(INK, rounded_path(rect, 3.5)) for rect in BARS]
paths += [(MINT, rounded_path(rect, 2)) for rect in DOTS]
svg_paths = ''.join(f'<path fill="{color}" d="{path}"/>' for color, path in paths)
write('assets/branding/tarteeb.svg',
      f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108"><rect width="108" height="108" rx="24" fill="{TEAL}"/>{svg_paths}</svg>\n')
raster('assets/branding/launcher.png', 512)
raster('docs/screenshots/brand-icon.png', 512)

res = 'android/app/src/main/res/'
vector_paths = ''.join(f'    <path android:fillColor="{color}" android:pathData="{path}"/>\n' for color, path in paths)
for name, size, background in [('brand_foreground', 108, False), ('brand_splash', 144, True)]:
    backdrop = f'    <path android:fillColor="{TEAL}" android:pathData="{rounded_path((0, 0, 108, 108), 24)}"/>\n' if background else ''
    write(res + f'drawable/{name}.xml',
          f'<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="{size}dp" android:height="{size}dp" android:viewportWidth="108" android:viewportHeight="108">\n{backdrop}{vector_paths}</vector>\n')
# White silhouette for launchers that apply system themed colors.
write(res + 'drawable/brand_monochrome.xml',
      '<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">\n' +
      ''.join(f'    <path android:fillColor="#FFFFFF" android:pathData="{path}"/>\n' for _, path in paths) + '</vector>\n')
for density, size in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
    raster(res + f'mipmap-{density}/ic_launcher.png', size)
for folder, monochrome in [('mipmap-anydpi-v26', False), ('mipmap-anydpi-v33', True)]:
    write(res + folder + '/ic_launcher.xml',
          '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
          '    <background android:drawable="@color/brand_background"/>\n'
          '    <foreground android:drawable="@drawable/brand_foreground"/>\n' +
          ('    <monochrome android:drawable="@drawable/brand_monochrome"/>\n' if monochrome else '') + '</adaptive-icon>\n')

catalog = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
for item in json.loads((catalog / 'Contents.json').read_text())['images']:
    size = round(float(item['size'].split('x')[0]) * float(item['scale'][:-1]))
    raster(str((catalog / item['filename']).relative_to(ROOT)), size)
for scale in [1, 2, 3]:
    suffix = '' if scale == 1 else f'@{scale}x'
    raster(f'ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage{suffix}.png', 144 * scale, rounded_background=True)
for size in [192, 512]:
    for maskable in ['', '-maskable']:
        raster(f'web/icons/Icon{maskable}-{size}.png', size)
raster('web/favicon.png', 32)
print('Generated launcher, splash, monochrome, web and iOS brand assets.')
