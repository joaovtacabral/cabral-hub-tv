#!/usr/bin/env python3
"""Gera a logo Cabral TV ("cabral" + pílula com play e "TV") em PNG.
Fonte: Bricolage Grotesque ExtraBold (OFL), em design/logo/fonts.
Uso: python3 design/logo/make_logo.py"""
import pathlib
from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[2]
FONT = ROOT / "design/logo/fonts/BricolageGrotesque-ExtraBold.ttf"
BG, WHITE, PURPLE = (14, 14, 16, 255), (255, 255, 255, 255), (145, 70, 255, 255)
SS = 4  # desenha 4x maior e reduz, pra borda lisa


def word_image(height):
    """Escrita sobre fundo transparente; height = altura da pílula."""
    ph = height * SS
    size = round(ph / 1.04)                  # fonte em relação à pílula
    f = ImageFont.truetype(str(FONT), size)
    ft = ImageFont.truetype(str(FONT), round(size * 0.64))
    cab = f.getbbox("cabral", anchor="ls")   # relativo à linha de base
    tvb = ft.getbbox("TV", anchor="ls")
    tv_h = -tvb[1]                           # altura das maiúsculas
    tv_w = tvb[2] - tvb[0]
    tri_h = tv_h * 0.92                      # play um pouco menor que as letras
    tri_w = tri_h * 0.9
    inner_gap = size * 0.1
    content_w = tri_w + inner_gap + tv_w
    pw = round(content_w + ph * 0.9)         # folga nas pontas da pílula
    gap = round(size * 0.24)
    cab_w = cab[2] - cab[0]
    w = cab_w + gap + pw
    # pílula centrada na altura das ascendentes de "cabral"
    asc = -cab[1]
    cy = ph / 2
    base = cy + asc / 2
    img = Image.new("RGBA", (w, ph), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.text((-cab[0], base), "cabral", font=f, fill=WHITE, anchor="ls")
    px = cab_w + gap
    d.rounded_rectangle((px, 0, px + pw - 1, ph - 1), radius=ph // 2, fill=PURPLE)
    cx0 = px + (pw - content_w) / 2
    # play com cantos arredondados (polígono + contorno com junta curva)
    tri = [(cx0, cy - tri_h / 2), (cx0 + tri_w, cy), (cx0, cy + tri_h / 2)]
    r = round(size * 0.035)
    inset = [(x + (r if i != 1 else -r), y + (r if i == 0 else -r if i == 2 else 0)) for i, (x, y) in enumerate(tri)]
    d.polygon(inset, fill=WHITE)
    d.line(inset + [inset[0]], fill=WHITE, width=r * 2, joint="curve")
    for x, y in inset:
        d.ellipse((x - r, y - r, x + r, y + r), fill=WHITE)
    d.text((cx0 + tri_w + inner_gap - tvb[0], cy + tv_h / 2), "TV", font=ft, fill=WHITE, anchor="ls")
    return img.resize((round(w / SS), height), Image.LANCZOS)


def canvas(w, h, word_w, dest):
    img = Image.new("RGBA", (w, h), BG)
    probe = word_image(100)
    wh = round(100 * word_w / probe.width)
    wd = word_image(wh)
    img.alpha_composite(wd, ((w - wd.width) // 2, (h - wd.height) // 2))
    img.convert("RGB").save(dest)


canvas(540, 405, 420, ROOT / "images/icon_fhd.png")
canvas(336, 210, 262, ROOT / "images/icon_hd.png")
canvas(1920, 1080, 900, ROOT / "images/splash_fhd.png")
top = word_image(70)
top.save(ROOT / "images/ui/logo_word.png")
print("topo:", top.size)
