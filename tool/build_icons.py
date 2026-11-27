"""Generates the app icons from assets/icon/app_icon_{light,dark}.png.

Run with Pillow installed:  python3 tool/build_icons.py
"""
import json
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, 'android/app/src/main/res')
IOS = os.path.join(ROOT, 'ios/Runner/Assets.xcassets/AppIcon.appiconset')

LIGHT_BG = (255, 255, 255)
DARK_BG = (48, 48, 48)
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}


def load(name):
    return Image.open(os.path.join(ROOT, 'assets/icon', name)).convert('RGBA')


def flatten(im, bg):
    """Full square: the rounded corners filled with the background."""
    out = Image.new('RGBA', im.size, bg + (255,))
    out.alpha_composite(im)
    return out.convert('RGB')


def without_background(im, bg):
    """The arch alone, on transparent."""
    out = im.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            p = px[x, y]
            if p[3] == 0 or max(abs(p[i] - bg[i]) for i in range(3)) <= 3:
                px[x, y] = (0, 0, 0, 0)
    return out


def frame_mask(light):
    """White silhouette of the arch's frame (for monochrome icons)."""
    out = Image.new('RGBA', light.size, (0, 0, 0, 0))
    src, dst = light.load(), out.load()
    for y in range(light.height):
        for x in range(light.width):
            r, g, b, a = src[x, y]
            lum = (r + g + b) / 3
            if a and lum < 200:
                # Soft edge between 160 and 200
                alpha = int(255 * min(1, (200 - lum) / 40))
                dst[x, y] = (255, 255, 255, alpha)
    return out


def adaptive_layer(im):
    """The 2048 artwork drawn as the visible 72dp of a 108dp layer."""
    canvas = Image.new('RGBA', (3072, 3072), (0, 0, 0, 0))
    canvas.alpha_composite(im, (512, 512))
    return canvas


def save(im, path, size):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.resize((size, size), Image.LANCZOS).save(path, optimize=True)


light, dark = load('app_icon_light.png'), load('app_icon_dark.png')

# iOS: one 1024 icon per appearance; Xcode makes the other sizes
for f in os.listdir(IOS):
    if f.endswith('.png'):
        os.remove(os.path.join(IOS, f))
save(flatten(light, LIGHT_BG), os.path.join(IOS, 'AppIcon.png'), 1024)
save(flatten(dark, DARK_BG), os.path.join(IOS, 'AppIcon-Dark.png'), 1024)
with open(os.path.join(IOS, 'Contents.json'), 'w') as f:
    json.dump({
        'images': [
            {'filename': 'AppIcon.png', 'idiom': 'universal',
             'platform': 'ios', 'size': '1024x1024'},
            {'appearances': [{'appearance': 'luminosity', 'value': 'dark'}],
             'filename': 'AppIcon-Dark.png', 'idiom': 'universal',
             'platform': 'ios', 'size': '1024x1024'},
        ],
        'info': {'author': 'xcode', 'version': 1},
    }, f, indent=2)

# Android adaptive icon: foreground arch over a plain background color.
# The night copies are used by launchers that follow dark mode.
fg_light = adaptive_layer(without_background(light, LIGHT_BG))
fg_dark = adaptive_layer(without_background(dark, DARK_BG))
mono = adaptive_layer(frame_mask(light))
for d, k in DENSITIES.items():
    save(fg_light, f'{RES}/mipmap-{d}/ic_launcher_foreground.png', int(108 * k))
    save(fg_dark, f'{RES}/mipmap-night-{d}/ic_launcher_foreground.png', int(108 * k))
    save(mono, f'{RES}/mipmap-{d}/ic_launcher_monochrome.png', int(108 * k))
    # Older Android (before adaptive icons): the rounded square as is
    save(light, f'{RES}/mipmap-{d}/ic_launcher.png', int(48 * k))
    # Notification icon: white frame, 24dp
    save(frame_mask(light).crop((330, 330, 1718, 1718)),
         f'{RES}/drawable-{d}/ic_notification.png', int(24 * k))
