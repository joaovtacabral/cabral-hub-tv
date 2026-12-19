#!/usr/bin/env bash
# Monta as duas peças do app:
#   out/cabral-hub-app.zip  o app em si (hub, Plasma, configurações), como biblioteca de
#                           componentes da Roku. É o que vai no release do GitHub.
#   out/stage/              o pacote que a TV instala: a cena Boot, a abertura, os ícones e
#                           uma cópia do app (app.zip) para quando não houver versão mais nova.
# A versão vem de shell/manifest (major.minor.build).
set -euo pipefail
cd "$(dirname "$0")"

versao() { awk -F= '/^major_version/{a=$2}/^minor_version/{b=$2}/^build_version/{c=$2}END{print a"."b"."c}' shell/manifest; }
V="$(versao)"

rm -rf out/stage out/lib out/cabral-hub-app.zip
mkdir -p out/lib out/stage/components out/stage/images out/stage/config

# biblioteca
cp -r components images fonts out/lib/
IFS=. read -r MA MI BU <<<"$V"
cat > out/lib/manifest <<M
title=Cabral Hub (app)
major_version=$MA
minor_version=$MI
build_version=$BU
sg_component_libs_provided=CabralHub
M
(cd out/lib && zip -qr ../cabral-hub-app.zip .)

# pacote da TV
cp -r shell/manifest shell/source out/stage/
cp shell/components/* out/stage/components/
cp components/Atualizacao.xml components/Atualizacao.brs out/stage/components/
cp images/icon_fhd.png images/icon_hd.png images/splash_fhd.png out/stage/images/
cp out/cabral-hub-app.zip out/stage/app.zip
echo "Cabral Hub $V: app $(du -h out/cabral-hub-app.zip | cut -f1)"
