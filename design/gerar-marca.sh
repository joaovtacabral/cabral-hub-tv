#!/usr/bin/env bash
# Gera as imagens da marca Plasma a partir de design/plasma-marca.html (precisa do Chromium).
# Uso: design/gerar-marca.sh
set -euo pipefail
cd "$(dirname "$0")/.."
B="$(command -v chromium || command -v google-chrome-stable || command -v chromium-browser)"
pagina="file://$PWD/design/plasma-marca.html"
mkdir -p images/plasma

tira() { # peça largura altura destino
  "$B" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --default-background-color=00000000 --window-size="$2,$3" --virtual-time-budget=3000 \
    --screenshot="$4" "$pagina#$1" >/dev/null 2>&1
  echo "$4 ($2x$3)"
}
tira logo 300 64 images/plasma/logo.png
# ícones da Roku agora são do Cabral Hub (design/gerar-marca-hub.sh)
# tira icon 540 405 images/icon_fhd.png
# tira iconhd 336 210 images/icon_hd.png
tira splash 1920 1080 images/plasma/splash.png  # abertura do Plasma dentro do hub; a da Roku é do Cabral Hub
tira celr 110 230 images/plasma/cel-r.png
tira celg 110 230 images/plasma/cel-g.png
tira celb 110 230 images/plasma/cel-b.png
