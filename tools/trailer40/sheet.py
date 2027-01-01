"""Contact sheet: one row per shot folder, evenly spaced frames with numbers.

    python sheet.py <frames dir> <out.jpg> shot [shot ...]
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

COLS = 6
W, H = 384, 216

root, out, names = Path(sys.argv[1]), sys.argv[2], sys.argv[3:]
sheet = Image.new("RGB", (W * COLS, H * len(names)))
draw = ImageDraw.Draw(sheet)
font = ImageFont.truetype("arial.ttf", 18)
for row, name in enumerate(names):
    files = sorted((root / name).glob("*.jpg"))
    if not files:
        continue
    for col in range(COLS):
        index = round(col * (len(files) - 1) / (COLS - 1))
        sheet.paste(Image.open(files[index]).resize((W, H)), (col * W, row * H))
        label = f"{name} {index}/{len(files) - 1}"
        draw.rectangle([col * W, row * H, col * W + 12 + draw.textlength(label, font=font), row * H + 24], fill="black")
        draw.text((col * W + 6, row * H + 3), label, font=font, fill="yellow")
sheet.save(out, quality=88)
