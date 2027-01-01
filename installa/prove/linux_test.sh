#!/usr/bin/env bash
# Prova linux.sh con pacchetti finti e una cartella utente finta, senza toccare il sistema.
set -uo pipefail
qui="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/web" "$tmp/casa"
printf '#!/bin/sh\necho "sudo $*" >>"%s/chiamate"\nexit 1\n' "$tmp" >"$tmp/bin/sudo"
# Un flatpak finto: niente è installato, e con il file "flatpak-guasto" non riesce a installare nulla.
printf '#!/bin/sh\necho "flatpak $*" >>"%s/chiamate"\n[ "$1" != info ] && ! [ -e "%s/flatpak-guasto" ]\n' "$tmp" "$tmp" >"$tmp/bin/flatpak"
# Un Moonlight finto, che si apre come un AppImage.
printf '#!/bin/sh\nmkdir squashfs-root && printf "#!/bin/sh\\necho moonlight\\n" >squashfs-root/AppRun && chmod +x squashfs-root/AppRun\n' >"$tmp/web/Moonlight-9.9.9-x86_64.AppImage"
moonlight_ok="$(sha256sum "$tmp/web/Moonlight-9.9.9-x86_64.AppImage" | cut -d' ' -f1)"
impronta="$moonlight_ok"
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
installa() { : >"$tmp/chiamate"; uscita="$(env -u XDG_DATA_HOME -u XDG_CONFIG_HOME HOME="$tmp/casa" PATH="$tmp/bin:$PATH" SUPEREXP_BASE="file://$tmp/web" MOONLIGHT_BASE="file://$tmp/web" MOONLIGHT_VERSIONE=9.9.9 MOONLIGHT_IMPRONTA="$impronta" bash -s -- "$@" <"$qui/../linux.sh" 2>&1)"; esito=$?; }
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
# Un GitHub finto, che ha solo una versione di prova: "latest" non esiste.
mkdir "$tmp/github"; curl_vero="$(command -v curl)"
cat >"$tmp/github/curl" <<FINE
#!/bin/sh
for ultimo; do :; done
case "\$ultimo" in
  https://api.github.com/*) printf '[\n  {\n    "tag_name": "v0.1.0-prova.2",\n    "name": "x"\n  }\n]\n' ;;
  */releases/download/v0.1.0-prova.2/*) exec "$curl_vero" -fsSL -o "\$5" "file://$tmp/web/\${ultimo##*/}" ;;
  *) exit 22 ;;
esac
FINE
chmod +x "$tmp/github/curl"
uscita="$(env -u SUPEREXP_BASE -u XDG_DATA_HOME -u XDG_CONFIG_HOME HOME="$tmp/casa" PATH="$tmp/github:$tmp/bin:$PATH" bash <"$qui/../linux.sh" 2>&1)"; esito=$?
verifica "solo versioni di prova pubblicate" '[ $esito = 0 ] && [ "$(versione)" = 2 ]'
echo alterato >"$tmp/web/$pacchetto"; installa
verifica "pacchetto alterato" '[ $esito != 0 ] && [ "$(versione)" = 2 ] && grep -q "non corrisponde" <<<"$uscita"'
echo "" >"$tmp/web/SHA256SUMS"; installa
verifica "impronta assente" '[ $esito != 0 ] && [ "$(versione)" = 2 ] && grep -q "manca l.impronta" <<<"$uscita"'
moonlight() { "$dati/superexp/moonlight/AppRun" 2>/dev/null || echo nessuno; }
touch "$tmp/flatpak-guasto"
impronta="$(printf '0%.0s' {1..64})"; installa --solo-moonlight
verifica "Moonlight alterato" '[ $esito != 0 ] && [ "$(moonlight)" = nessuno ] && grep -q "non corrisponde" <<<"$uscita"'
pubblica 3; installa
verifica "SuperExp si installa anche se Moonlight non riesce" '[ $esito = 0 ] && [ "$(versione)" = 3 ] && grep -q "te lo propone SuperExp" <<<"$uscita"'
impronta="$moonlight_ok"; installa --solo-moonlight
verifica "Moonlight senza Flatpak" '[ $esito = 0 ] && [ "$(moonlight)" = moonlight ] && [ "$(versione)" = 3 ]'
verifica "nessun file lasciato in giro" '! ls -d "$dati"/superexp/scarico.* >/dev/null 2>&1'
installa --solo-moonlight
verifica "Moonlight non si riscarica" '[ $esito = 0 ] && grep -q "già installato" <<<"$uscita"'
installa --inventato
verifica "opzione sconosciuta" '[ $esito != 0 ] && [ "$(versione)" = 3 ]'
exit $falliti
