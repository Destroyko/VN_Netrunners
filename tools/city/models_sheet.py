"""Склеивает ряды из build_models.py --sheet в один лист с подписями.

Запуск:  python tools/city/models_sheet.py <папка с towers.png, mid.png, low.png, ads.png> <лист.png>
"""
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

FONT = Path(__file__).resolve().parents[2] / "assets/fonts/IBMPlexSans-Variable.ttf"
ROWS = (("towers", "Башни корпораций"), ("mid", "Высотки и дома среднего плана"),
        ("low", "Низкие дома"), ("ads", "Билборды и вывески"))
WIDTH, PAD, HEAD = 2000, 40, 70


def crop(path):
    img = Image.open(path).convert("RGB")
    back = img.getpixel((2, 2))
    diff = ImageChops.difference(img, Image.new("RGB", img.size, back)).convert("L").point(lambda v: 255 if v > 12 else 0)
    return img.crop(diff.getbbox()), back


def main():
    folder, out = Path(sys.argv[1]), Path(sys.argv[2])
    parts, back = [], None
    for name, title in ROWS:
        img, back = crop(folder / f"{name}.png")
        k = min((WIDTH - 2 * PAD) / img.width, 1100 / img.height, 1.0)
        parts.append((title, img.resize((round(img.width * k), round(img.height * k)), Image.LANCZOS)))
    sheet = Image.new("RGB", (WIDTH, sum(HEAD + p.height + PAD for _, p in parts) + PAD), back)
    draw, y = ImageDraw.Draw(sheet), PAD // 2
    for title, img in parts:
        draw.text((PAD, y + 12), title, font=ImageFont.truetype(str(FONT), 34), fill="#F2EDE4")
        sheet.paste(img, ((WIDTH - img.width) // 2, y + HEAD))
        y += HEAD + img.height + PAD
    sheet.save(out)


if __name__ == "__main__":
    main()
