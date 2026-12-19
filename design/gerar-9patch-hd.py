#!/usr/bin/env python3
"""Corta as 9-patches do app em 9 imagens comuns, para TVs com interface 720p.

A Roku reduz o app (feito em 1080p) para 720p, mas desenha mal as 9-patches reduzidas: o
canto sai menor que o espaço dele e o contorno não fecha. Imagem comum ela reduz direito.
Nessas TVs o componente Nove (components/common/Nove) monta a borda com estes pedaços.

Saída:
  images/ui/nove/<nome>/{te,t,td,e,c,d,be,b,bd}.png  cantos, lados e miolo
  components/common/NoveDados.brs                     tamanho dos cantos de cada uma

Uso: python3 -I design/gerar-9patch-hd.py
"""
from pathlib import Path

from PIL import Image

RAIZ = Path(__file__).resolve().parent.parent
ORIGEM = RAIZ / "images/ui"
DESTINO = ORIGEM / "nove"
DADOS = RAIZ / "components/common/NoveDados.brs"


def faixa(linha):
    """Primeiro e último pixel marcados (preto opaco) na borda da 9-patch."""
    marc = [i for i, a in enumerate(linha) if a > 128]
    return (marc[0], marc[-1] + 1) if marc else (len(linha) // 2, len(linha) // 2 + 1)


def cortar(caminho):
    nome = caminho.name.removesuffix(".9.png")
    im = Image.open(caminho).convert("RGBA")
    w, h = im.size
    img = im.crop((1, 1, w - 1, h - 1))
    cw, ch = img.size
    x0, x1 = faixa([im.getpixel((x, 0))[3] for x in range(1, w - 1)])
    y0, y1 = faixa([im.getpixel((0, y))[3] for y in range(1, h - 1)])
    xs = {"e": (0, x0), "": (x0, x1), "d": (x1, cw)}
    ys = {"t": (0, y0), "": (y0, y1), "b": (y1, ch)}
    pasta = DESTINO / nome
    pasta.mkdir(parents=True, exist_ok=True)
    for yn, (ya, yb) in ys.items():
        for xn, (xa, xb) in xs.items():
            arq = (yn + xn) or "c"
            if xb > xa and yb > ya:
                img.crop((xa, ya, xb, yb)).save(pasta / f"{arq}.png")
    return nome, (x0, y0, cw - x1, ch - y1)


dados = dict(cortar(p) for p in sorted(ORIGEM.glob("*.9.png")))
linhas = [
    "' Gerado por design/gerar-9patch-hd.py: não editar à mão.",
    "' Tamanho dos cantos de cada 9-patch de images/ui, em pixels de 1080p: [esq, topo, dir, baixo].",
    "function noveDados() as object",
    "    return {",
]
for nome, (e, t, d, b) in dados.items():
    linhas.append(f'        "{nome}": [{e}, {t}, {d}, {b}]')
linhas += ["    }", "end function", ""]
DADOS.write_text("\n".join(linhas))
for nome, v in dados.items():
    print(nome, v)
