#!/usr/bin/env bash
# Prova linux.sh con pacchetti finti e una cartella utente finta, senza toccare il sistema.
set -uo pipefail
qui="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/web" "$tmp/casa"
printf '#!/bin/sh\necho "sudo $*" >>"%s/chiamate"\nexit 1\n' "$tmp" >"$tmp/bin/sudo"
printf '#!/bin/sh\necho "flatpak $*" >>"%s/chiamate"\n[ "$1" != info ]\n' "$tmp" >"$tmp/bin/flatpak"
chmod +x "$tmp"/bin/*
pacchetto=superexp-ricevitore-linux-x64.tar.gz
dati="$tmp/casa/.local/share"
falliti=0

pubblica() { # versione
  mkdir -p "$tmp/superexp"
  printf '#!/bin/sh\necho %s\n' "$1" >"$tmp/superexp/superexp"; chmod +x "$tmp/superexp/superexp"
  echo '<svg/>' >"$tmp/superexp/superexp.svg"
  tar -czf "$tmp/web/$pacchetto" -C "$tmp" superexp
  (cd "$tmp/web" && sha256sum "$pacchetto" >SHA256SUMS)
}
installa() { : >"$tmp/chiamate"; uscita="$(env -u XDG_DATA_HOME -u XDG_CONFIG_HOME HOME="$tmp/casa" PATH="$tmp/bin:$PATH" SUPEREXP_BASE="file://$tmp/web" bash -s -- "$@" <"$qui/../linux.sh" 2>&1)"; esito=$?; }
versione() { "$dati/superexp/app/superexp" 2>/dev/null || echo nessuna; }
verifica() { # nome, condizione
  if eval "$2"; then echo "ok   $1"; else echo "NO   $1 (esito $esito, versione $(versione)): $uscita"; falliti=1; fi
}

installa
verifica "nessuna versione pubblicata" '[ $esito != 0 ] && [ "$(versione)" = nessuna ] && grep -q "non riesco a scaricare" <<<"$uscita"'
pubblica 1; installa
verifica "prima installazione" '[ $esito = 0 ] && [ "$(versione)" = 1 ] && grep -q Fatto <<<"$uscita"'
verifica "voce nel menu" 'grep -qx "Exec=\"$dati/superexp/app/superexp\"" "$dati/applications/io.github.thomasmilici.superexp.desktop" && [ -s "$dati/icons/hicolor/scalable/apps/io.github.thomasmilici.superexp.svg" ]'
verifica "nessuna password chiesta" '! grep -q sudo "$tmp/chiamate"'
verifica "Moonlight solo per questo utente" 'grep -q "flatpak install --user .*com.moonlight_stream.Moonlight" "$tmp/chiamate"'
verifica "avvio automatico solo se chiesto" '[ ! -e "$tmp/casa/.config/autostart/io.github.thomasmilici.superexp.desktop" ]'
pubblica 2; installa --avvio-automatico
verifica "aggiornamento" '[ $esito = 0 ] && [ "$(versione)" = 2 ] && [ "$("$dati/superexp/precedente/superexp")" = 1 ]'
verifica "avvio automatico" '[ -s "$tmp/casa/.config/autostart/io.github.thomasmilici.superexp.desktop" ]'
echo alterato >"$tmp/web/$pacchetto"; installa
verifica "pacchetto alterato" '[ $esito != 0 ] && [ "$(versione)" = 2 ] && grep -q "non corrisponde" <<<"$uscita"'
echo "" >"$tmp/web/SHA256SUMS"; installa
verifica "impronta assente" '[ $esito != 0 ] && [ "$(versione)" = 2 ] && grep -q "manca l.impronta" <<<"$uscita"'
exit $falliti
