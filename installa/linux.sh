#!/usr/bin/env bash
# Installa il ricevitore SuperExp su Ubuntu e Debian (64 bit).
set -euo pipefail

BASE="${SUPEREXP_BASE:-https://github.com/thomasmilici/SuperExp/releases/latest/download}"
PACCHETTO="superexp-ricevitore-linux-amd64.deb"

errore() { printf '\nErrore: %s\n' "$1" >&2; exit 1; }

scarica() {
  curl -fsSL --retry 3 -o "$2" "$BASE/$1" ||
    errore "non riesco a scaricare $1. Controlla la connessione, oppure la prima versione non è ancora uscita."
}

installa_moonlight() {
  if command -v moonlight >/dev/null || command -v moonlight-qt >/dev/null ||
     flatpak info com.moonlight_stream.Moonlight >/dev/null 2>&1; then
    echo "Moonlight è già installato."
    return
  fi
  echo "Installo Moonlight..."
  command -v flatpak >/dev/null || sudo apt-get install -y flatpak
  sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  sudo flatpak install -y flathub com.moonlight_stream.Moonlight
}

principale() {
  [ "$(uname -s)" = Linux ] || errore "questo script è per Linux."
  [ "$(uname -m)" = x86_64 ] || errore "per ora serve un processore a 64 bit Intel o AMD."
  command -v apt-get >/dev/null || errore "per ora sono supportati Ubuntu e Debian."
  command -v curl >/dev/null || errore "manca curl. Installalo con: sudo apt install curl"

  # Non locale: serve ancora quando lo script esce e la cartella va tolta.
  cartella="$(mktemp -d)"
  trap 'rm -rf "$cartella"' EXIT
  chmod 755 "$cartella"

  echo "Scarico SuperExp..."
  scarica "$PACCHETTO" "$cartella/$PACCHETTO"
  scarica SHA256SUMS "$cartella/SHA256SUMS"
  grep -E "^[0-9a-f]{64} [ *]$PACCHETTO\$" "$cartella/SHA256SUMS" >"$cartella/impronta" ||
    errore "manca l'impronta del pacchetto. Non installo nulla."
  (cd "$cartella" && sha256sum --check --status impronta) ||
    errore "il pacchetto scaricato non corrisponde all'originale. Non installo nulla."

  echo "Installo SuperExp. Ti verrà chiesta la password di questo computer."
  sudo apt-get update
  sudo apt-get install -y "$cartella/$PACCHETTO"
  installa_moonlight
  printf '\nFatto. Apri SuperExp e scrivi il codice mostrato sul PC da gioco.\n'
}

principale "$@"
