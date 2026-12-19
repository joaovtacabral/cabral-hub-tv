# Gera os fundos dos canais, um por categoria: mosaico de pixels grandes na cor da categoria
# (opção V2 de design/plasma-canais-fundos.html). Servem ao cartão e ao destaque do topo.
# Uso: python3 design/gerar-fundos-canais.py images/canais
import math, random, sys
from PIL import Image, ImageDraw
OUT = sys.argv[1]
CATS = {  # cor, manchas de brilho (x, y, raio) em 0..1
    "geral": ("#8E9BB0", [(.75, .3, .45), (.2, .9, .35)]),
    "noticias": ("#FF3B30", [(.85, .2, .5), (.3, .8, .3)]),
    "esportes": ("#34C759", [(.5, 1.0, .6), (.9, .2, .3)]),
    "infantil": ("#FFCC00", [(.2, .2, .4), (.8, .8, .45)]),
    "filmes": ("#0A84FF", [(.8, .5, .55), (.1, .1, .25)]),
    "variedades": ("#FF9500", [(.3, .3, .45), (.9, .9, .35)]),
    "musica": ("#FF2D78", [(.5, .5, .5)]),
    "educacao": ("#30C0D8", [(.9, .9, .55), (.15, .35, .3)]),
    "religiao": ("#AF52DE", [(.5, .0, .55), (.5, 1.1, .3)]),
    "24h": ("#5E5CE6", [(.0, .5, .5), (1.0, .5, .5)]),
    "adultos": ("#C0182A", [(.7, .7, .5)]),
}
W, H, C = 1280, 720, 80
for nome, (cor, manchas) in CATS.items():
    r, g, b = [int(cor[i:i + 2], 16) for i in (1, 3, 5)]
    rnd = random.Random(nome)
    im = Image.new("RGB", (W, H), (11, 11, 12))
    d = ImageDraw.Draw(im)
    for cy in range(0, H, C):
        for cx in range(0, W, C):
            x, y = (cx + C / 2) / W, (cy + C / 2) / H
            f = min(1, sum(math.exp(-((x - bx) ** 2 + (y - by) ** 2) / (br * br)) for bx, by, br in manchas))
            f = round(min(1, f ** 1.3) * (0.6 + 0.4 * rnd.random()) * 5) / 5  # degraus, como pixel de verdade
            v = lambda c: int(13 + c * f * 0.5)
            d.rounded_rectangle([cx + 3, cy + 3, cx + C - 4, cy + C - 4], radius=8, fill=(v(r), v(g), v(b)))
    im.save(f"{OUT}/{nome}.jpg", quality=85)
