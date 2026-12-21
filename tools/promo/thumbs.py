"""Thumbnails "versus" (herói x chefe) com logo e chamada.

Uso: python thumbs.py <heroi.png> <chefe.png> <logo.png> <pasta_saida>
Gera thumb_horizontal.png (1920x1080, YouTube) e thumb_vertical.png (1080x1920, Shorts/Reels).
As imagens de entrada são quadros tirados das gravações (ffmpeg -ss T -i clip.mp4 -frames:v 1 x.png).
Ajuste HERO_BOX/BOSS_BOX (recorte de cada quadro: x0, y0, x1, y1) para outros quadros.
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from edit_trailer import GOLD, WHITE, text_png  # noqa: E402

HERO_BOX = (0, 950, 960, 1712)   # Mossy Adulto (14_boss_luta2 @ 12.5 s)
BOSS_BOX = (0, 350, 960, 1450)   # Runebark (12_boss_revela @ 2.6 s)


def punch(img):
    img = ImageEnhance.Color(img).enhance(1.3)
    img = ImageEnhance.Contrast(img).enhance(1.15)
    return ImageEnhance.Brightness(img).enhance(1.12)


def cover(img, w, h, focus=(0.5, 0.5)):
    k = max(w / img.width, h / img.height)
    img = img.resize((math.ceil(img.width * k), math.ceil(img.height * k)), Image.LANCZOS)
    x = int((img.width - w) * focus[0])
    y = int((img.height - h) * focus[1])
    return img.crop((x, y, x + w, y + h))


def vignette(w, h, strength=0.75):
    m = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(m)
    d.ellipse((-w * 0.25, -h * 0.25, w * 1.25, h * 1.25), fill=255)
    m = m.filter(ImageFilter.GaussianBlur(min(w, h) * 0.18))
    dark = Image.new("RGBA", (w, h), (0, 0, 0, int(255 * strength)))
    dark.putalpha(m.point(lambda v: int((255 - v) * strength)))
    return dark


def place(canvas, img, cx, cy):
    canvas.alpha_composite(img, (int(cx - img.width / 2), int(cy - img.height / 2)))


def main():
    hero_p, boss_p, logo_p, outdir = sys.argv[1:5]
    hero = punch(Image.open(hero_p).convert("RGB").crop(HERO_BOX))
    boss = punch(Image.open(boss_p).convert("RGB").crop(BOSS_BOX))
    logo = Image.open(logo_p).convert("RGBA")
    cta = text_png([("EM BREVE NO ROBLOX", 92, GOLD)], None)

    # Horizontal: herói à esquerda, chefe à direita, logo no centro-topo.
    W, H = 1920, 1080
    left = cover(hero, W // 2 + 260, H, (0.85, 0.5))
    right = cover(boss, W // 2 + 260, H, (0.5, 0.3))
    t = Image.new("RGB", (W, H))
    t.paste(left, (-230, 0))
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon([(1060, 0), (W, 0), (W, H), (860, H)], fill=255)
    rr = Image.new("RGB", (W, H))
    rr.paste(right, (W - right.width + 130, 0))
    t.paste(rr, (0, 0), mask)
    t = t.convert("RGBA")
    line = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(line).line([(1060, 0), (860, H)], fill=GOLD + (255,), width=12)
    glow = line.filter(ImageFilter.GaussianBlur(26))
    for _ in range(3):
        t.alpha_composite(glow)
    t.alpha_composite(line)
    t.alpha_composite(vignette(W, H, 0.7))
    lg = logo.resize((860, round(logo.height * 860 / logo.width)), Image.LANCZOS)
    place(t, lg, W // 2, 250)
    place(t, cta, W // 2, H - 120)
    t.convert("RGB").save(os.path.join(outdir, "thumb_horizontal.png"))

    # Vertical: logo no topo, chefe no meio, herói embaixo (o essencial dentro do recorte 3:4 central).
    W, H = 1080, 1920
    v = Image.new("RGB", (W, H))
    v.paste(cover(hero, W, H - 850, (0.9, 0.5)), (0, 850))
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).polygon([(0, 0), (W, 0), (W, 980), (0, 1120)], fill=255)
    bb = Image.new("RGB", (W, H))
    bb.paste(cover(boss, W, 1120, (0.5, 0.3)), (0, 0))
    v.paste(bb, (0, 0), mask)
    v = v.convert("RGBA")
    line = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(line).line([(0, 1120), (W, 980)], fill=GOLD + (255,), width=12)
    glow = line.filter(ImageFilter.GaussianBlur(26))
    for _ in range(3):
        v.alpha_composite(glow)
    v.alpha_composite(line)
    v.alpha_composite(vignette(W, H, 0.7))
    lg = logo.resize((900, round(logo.height * 900 / logo.width)), Image.LANCZOS)
    place(v, lg, W // 2, 420)
    place(v, text_png([("EM BREVE NO ROBLOX", 80, GOLD)], None), W // 2, 1700)
    v.convert("RGB").save(os.path.join(outdir, "thumb_vertical.png"))
    print("ok")


if __name__ == "__main__":
    main()
