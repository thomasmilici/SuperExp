#!/usr/bin/env bash
# Porta i download del README alla versione appena creata e li scrive in uscita, per la pagina della versione.
# Uso: download.sh <versione> <pacchetti...>. Un pacchetto che manca tiene il collegamento alla sua ultima versione.
set -euo pipefail
cd "$(dirname "$0")/../.."
versione="$1"; shift
sed -i -E "/^<!-- download:/,/^<!-- fine download/ s/^\*\*Versione .*\*\*$/**Versione $versione**/" README.md
for file in "$@"; do
  sed -i -E "s#(/releases/download/)[^/]+/${file##*/}#\1v$versione/${file##*/}#" README.md
done
sed -n '/^<!-- download:/,/^<!-- fine download/ { /^<!--/d; s#src="assets/#src="https://raw.githubusercontent.com/thomasmilici/SuperExp/main/assets/#; p }' README.md
