#!/usr/bin/env bash
# Publica uma versão nova: as TVs com o Cabral Hub pegam sozinhas na próxima vez que abrirem.
# Uso: ./release.sh 1.2.0 "o que mudou"
# Troca a versão em shell/manifest, monta o app (build.sh), faz o commit e a tag vX.Y.Z e cria
# o release no GitHub com o out/cabral-hub-app.zip anexado. O repositório precisa ser público
# para a TV conseguir baixar.
set -euo pipefail
cd "$(dirname "$0")"
V="${1:?uso: ./release.sh X.Y.Z \"notas\"}"
NOTAS="${2:-}"
[[ "$V" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "versão no formato X.Y.Z" >&2; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "há mudanças sem commit" >&2; exit 1; }
git rev-parse "v$V" >/dev/null 2>&1 && { echo "a tag v$V já existe" >&2; exit 1; }

IFS=. read -r MA MI BU <<<"$V"
sed -i "s/^major_version=.*/major_version=$MA/; s/^minor_version=.*/minor_version=$MI/; s/^build_version=.*/build_version=$BU/" shell/manifest
./build.sh
git add shell/manifest
git commit -q -m "Versão $V"
git tag -s "v$V" -m "Versão $V"
git push -q origin HEAD "v$V"
gh release create "v$V" out/cabral-hub-app.zip --title "Cabral Hub $V" --notes "${NOTAS:-Versão $V}"
echo "Publicado: v$V"
