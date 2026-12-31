#!/usr/bin/env bash
# Prova linux.sh con pacchetti finti e senza toccare il sistema.
set -uo pipefail
qui="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/web"
for c in sudo flatpak apt-get; do printf '#!/bin/sh\necho "%s $*" >>"%s/chiamate"\n' "$c" "$tmp" >"$tmp/bin/$c"; done
printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/moonlight"
chmod +x "$tmp"/bin/*
deb=superexp-ricevitore-linux-amd64.deb
falliti=0
caso() { # nome, esito atteso, testo atteso
  : >"$tmp/chiamate"
  uscita="$(PATH="$tmp/bin:$PATH" SUPEREXP_BASE="file://$tmp/web" bash <"$qui/../linux.sh" 2>&1)"; esito=$?
  installato=no; grep -q "install -y .*$deb" "$tmp/chiamate" && installato=si
  if { [ "$2" = ok ] && [ $esito = 0 ] && [ $installato = si ]; } || { [ "$2" = no ] && [ $esito != 0 ] && [ $installato = no ]; } && grep -q "$3" <<<"$uscita"
  then echo "ok   $1"; else echo "NO   $1 (esito $esito, installato $installato): $uscita"; falliti=1; fi
}
caso "nessuna versione pubblicata" no "non riesco a scaricare"
echo finto >"$tmp/web/$deb"
(cd "$tmp/web" && sha256sum "$deb" >SHA256SUMS)
caso "pacchetto integro" ok "Fatto"
echo alterato >"$tmp/web/$deb"
caso "pacchetto alterato" no "non corrisponde"
echo "" >"$tmp/web/SHA256SUMS"
caso "impronta assente" no "manca l'impronta"
exit $falliti
