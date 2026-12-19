#!/usr/bin/env bash
# Gera as imagens da marca Cabral Hub a partir de design/cabral-hub-pecas.html (precisa do Chromium).
# Uso: design/gerar-marca-hub.sh
set -euo pipefail
cd "$(dirname "$0")/.."
B="$(command -v chromium || command -v google-chrome-stable || command -v chromium-browser)"
pagina="file://$PWD/design/cabral-hub-pecas.html"

tira() { # peça largura altura destino
  "$B" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --default-background-color=00000000 --window-size="$2,$3" --virtual-time-budget=4000 \
    --screenshot="$4" "$pagina#$1" >/dev/null 2>&1
  echo "$4 ($2x$3)"
}
tira logo 600 120 images/ui/logo_word.png
# o logo é cortado no que tem desenho, para o Poster usar a proporção certa
python3 -c "
from PIL import Image
im=Image.open('images/ui/logo_word.png').convert('RGBA'); im=im.crop(im.split()[3].getbbox()); im.save('images/ui/logo_word.png'); print('logo', im.size)"
tira icon 540 405 images/icon_fhd.png
tira iconhd 290 218 images/icon_hd.png  # tamanho pedido pela Roku para HD (4:3, como o FHD)
tira splash 1920 1080 images/splash_fhd.png
