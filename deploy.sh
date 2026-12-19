#!/usr/bin/env bash
# Empacota o app e instala na Roku pelo modo desenvolvedor.
# Uso: ./deploy.sh            (usa ROKU_IP; se não houver, acha a TV na rede)
# A senha de desenvolvedor da TV fica em ~/.config/roku-dev (uma linha, só a senha).
set -euo pipefail

cd "$(dirname "$0")"
IP_CACHE="$HOME/.config/roku-ip"
# qual Roku procurar na rede: ROKU_NOME (o nome dela em Configurações > Sistema > Sobre).
# Sem ele, serve a primeira Roku com o modo desenvolvedor ligado.
ROKU_NOME="${ROKU_NOME:-}"

is_tv() {
  local info
  info="$(curl -s -m 1 "http://$1:8060/query/device-info" 2>/dev/null)" || return 1
  grep -q "<developer-enabled>true</developer-enabled>" <<<"$info" || return 1
  [[ -z "$ROKU_NOME" ]] || grep -qF "<user-device-name>$ROKU_NOME</user-device-name>" <<<"$info"
}

# o roteador troca o IP da TV às vezes: tenta o último conhecido e, se falhar, procura na rede
find_tv() {
  if [[ -f "$IP_CACHE" ]] && is_tv "$(cat "$IP_CACHE")"; then cat "$IP_CACHE"; return; fi
  local net
  net="$(ip -4 route get 1.1.1.1 | grep -oP 'src \K[0-9.]+' | cut -d. -f1-3)"
  for i in $(seq 1 254); do
    ( is_tv "$net.$i" && echo "$net.$i" ) &
  done | head -n1
}

ROKU_IP="${ROKU_IP:-$(find_tv)}"
if [[ -z "$ROKU_IP" ]]; then
  echo "Não achei a TV na rede (ela está ligada?)." >&2
  exit 1
fi
echo "$ROKU_IP" > "$IP_CACHE"
echo "TV em $ROKU_IP"
PASS_FILE="${ROKU_PASS_FILE:-$HOME/.config/roku-dev}"

if [[ ! -f "$PASS_FILE" ]]; then
  echo "Crie $PASS_FILE com a senha de desenvolvedor da TV." >&2
  exit 1
fi
PASS="$(head -n1 "$PASS_FILE")"

rm -f out/cabral-hub.zip
./build.sh
# Plasma: roda inteiro na TV (components/plasma/PlasmaMotor). Vão no pacote, como ponto de
# partida, as listas de ~/.config/cabral-hub/plasma.json e as M3U locais dela (arquivo ou
# pasta); depois tudo se muda pelo * na TV. O caminho antigo (~/.config/cabral-tv/zap.json)
# também vale.
CONF="$HOME/.config/cabral-hub/plasma.json"
[[ -f "$CONF" || ! -f "$HOME/.config/cabral-tv/zap.json" ]] || CONF="$HOME/.config/cabral-tv/zap.json"
python3 -I - "$CONF" out/stage/config <<'PY'
import json, os, shutil, sys
from pathlib import Path
conf, destino = Path(sys.argv[1]), Path(sys.argv[2])
try:
    listas = json.loads(conf.read_text()).get("listas") or []
except (OSError, ValueError):
    listas = []
pasta = destino / "plasma-listas"
saida, n = [], 0
for b in listas:
    fonte, testar = (b.get("fonte"), b.get("testar", True)) if isinstance(b, dict) else (b, True)
    if not fonte:
        continue
    if fonte.startswith(("http://", "https://")):
        saida.append({"fonte": fonte, "testar": testar is not False})
        continue
    p = Path(fonte).expanduser()
    arquivos = sorted(x for x in p.iterdir() if x.is_file() and x.suffix.lower() in (".m3u", ".m3u8")) if p.is_dir() else [p] if p.is_file() else []
    for a in arquivos:
        pasta.mkdir(exist_ok=True)
        n += 1
        shutil.copy(a, pasta / f"{n}.m3u")
        saida.append({"fonte": f"pkg:/config/plasma-listas/{n}.m3u", "testar": testar is not False})
# sem isso, conteúdo adulto fica de fora (ZAP_ADULTOS é o nome antigo)
adultos = (os.environ.get("PLASMA_ADULTOS") or os.environ.get("ZAP_ADULTOS")) == "1"
# chave do TMDB (v3, "Chave da API") para as recomendações: TMDB_KEY ou o arquivo tmdb ao lado da conf
tmdb = os.environ.get("TMDB_KEY", "").strip()
if not tmdb:
    try:
        tmdb = (conf.parent / "tmdb").read_text().split()[0]
    except (OSError, IndexError):
        tmdb = ""
(destino / "plasma.json").write_text(json.dumps({"listas": saida, "adultos": adultos, "tmdb": tmdb}))
print(f"Plasma: {len(saida)} lista(s) no pacote ({n} local/locais), adultos {'liberado' if adultos else 'bloqueado'}, recomendações {'com TMDB' if tmdb else 'desligadas (sem chave do TMDB)'}")
PY
(cd out/stage && zip -qr ../cabral-hub.zip .)
echo "Pacote: out/cabral-hub.zip ($(du -h out/cabral-hub.zip | cut -f1))"

resp="$(curl -sS --digest --user "rokudev:$PASS" \
  -F "mysubmit=Install" -F "archive=@out/cabral-hub.zip" \
  "http://$ROKU_IP/plugin_install")"

msg="$(grep -oE "'(Install Success|Install Failure|Identical to previous version)[^']*'|<font color=\"red\">[^<]*" <<<"$resp" | head -3 || true)"
echo "${msg:-$resp}" | sed 's/<font color="red">//'
echo "Logs do app: nc $ROKU_IP 8085"
