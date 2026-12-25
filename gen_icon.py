import sys
sys.path.insert(0, r'C:\users\chris\appdata\roaming\python\python313\site-packages')

from PIL import Image, ImageDraw
import os
import math

# App dark purple background color
BG_COLOR = (22, 14, 32, 255)        # very dark purple matching app
CARD_BG = (232, 226, 245, 255)      # light lavender for the note card
CARD_BORDER = (148, 128, 180, 255)  # medium purple border
LINE_COLOR = (145, 128, 172, 210)   # muted purple lines on the note

def draw_icon(size):
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    # --- Rounded square background ---
    radius = int(size * 0.22)
    draw.rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=BG_COLOR)

    # --- Note card ---
    card_w = int(size * 0.42)
    card_h = int(size * 0.50)
    card_x = (size - card_w) // 2
    card_y = (size - card_h) // 2

    card_radius = int(size * 0.09)

    # Card shadow (subtle)
    shadow_offset = int(size * 0.02)
    draw.rounded_rectangle(
        [card_x + shadow_offset, card_y + shadow_offset,
         card_x + card_w + shadow_offset, card_y + card_h + shadow_offset],
        radius=card_radius,
        fill=(10, 5, 20, 90)
    )

    # Card background
    draw.rounded_rectangle(
        [card_x, card_y, card_x + card_w, card_y + card_h],
        radius=card_radius,
        fill=CARD_BG
    )

    # Card border
    draw.rounded_rectangle(
        [card_x, card_y, card_x + card_w, card_y + card_h],
        radius=card_radius,
        outline=CARD_BORDER,
        width=max(1, int(size * 0.014))
    )

    # --- Lines on the note ---
    num_lines = 3
    line_start_x = card_x + int(card_w * 0.16)
    line_end_x = card_x + int(card_w * 0.84)
    line_h = max(1, int(size * 0.028))

    # Space lines in the middle of the card
    top_margin = int(card_h * 0.28)
    bottom_margin = int(card_h * 0.18)
    usable_h = card_h - top_margin - bottom_margin
    spacing = usable_h // (num_lines + 1)

    for i in range(1, num_lines + 1):
        ly = card_y + top_margin + spacing * i
        draw.rounded_rectangle(
            [line_start_x, ly - line_h // 2,
             line_end_x, ly + line_h // 2],
            radius=line_h // 2,
            fill=LINE_COLOR
        )

    return img


# Sizes needed for Android mipmap
SIZES = {
    'mipmap-mdpi':    48,
    'mipmap-hdpi':    72,
    'mipmap-xhdpi':   96,
    'mipmap-xxhdpi':  144,
    'mipmap-xxxhdpi': 192,
}

RES_DIR = r'C:\Users\chris\source\learning\flutter\notel\android\app\src\main\res'

for folder, size in SIZES.items():
    img = draw_icon(size)
    out_dir = os.path.join(RES_DIR, folder)
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, 'ic_launcher.png')
    img.save(path)
    # Also save as foreground (same image — background is transparent outside rounded rect)
    path_fg = os.path.join(out_dir, 'ic_launcher_foreground.png')
    img.save(path_fg)
    print(f"Saved {size}x{size} -> {path}")

# Also generate for iOS (1024x1024 is the most important)
IOS_DIR = r'C:\Users\chris\source\learning\flutter\notel\ios\Runner\Assets.xcassets\AppIcon.appiconset'
ios_sizes = {
    'Icon-App-1024x1024@1x.png': 1024,
    'Icon-App-20x20@1x.png': 20,
    'Icon-App-20x20@2x.png': 40,
    'Icon-App-20x20@3x.png': 60,
    'Icon-App-29x29@1x.png': 29,
    'Icon-App-29x29@2x.png': 58,
    'Icon-App-29x29@3x.png': 87,
    'Icon-App-40x40@1x.png': 40,
    'Icon-App-40x40@2x.png': 80,
    'Icon-App-40x40@3x.png': 120,
    'Icon-App-60x60@2x.png': 120,
    'Icon-App-60x60@3x.png': 180,
    'Icon-App-76x76@1x.png': 76,
    'Icon-App-76x76@2x.png': 152,
    'Icon-App-83.5x83.5@2x.png': 167,
}

for fname, size in ios_sizes.items():
    img = draw_icon(size)
    path = os.path.join(IOS_DIR, fname)
    img.save(path)
    print(f"Saved iOS {size}x{size} -> {fname}")

# Web icons
WEB_DIR = r'C:\Users\chris\source\learning\flutter\notel\web\icons'
web_sizes = {
    'Icon-192.png': 192,
    'Icon-512.png': 512,
    'Icon-maskable-192.png': 192,
    'Icon-maskable-512.png': 512,
}
for fname, size in web_sizes.items():
    img = draw_icon(size)
    path = os.path.join(WEB_DIR, fname)
    img.save(path)
    print(f"Saved web {size}x{size} -> {fname}")

favicon = draw_icon(16)
favicon.save(r'C:\Users\chris\source\learning\flutter\notel\web\favicon.png')
print("Done!")
