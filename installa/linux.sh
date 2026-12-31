#!/usr/bin/env bash
# Installa il ricevitore SuperExp su Linux a 64 bit, solo per l'utente corrente: non serve la password.
# Con --avvio-automatico SuperExp si apre a ogni accesso.
set -euo pipefail

BASE="${SUPEREXP_BASE:-https://github.com/thomasmilici/SuperExp/releases/latest/download}"
PACCHETTO="superexp-ricevitore-linux-x64.tar.gz"
ID="io.github.thomasmilici.superexp"
MOONLIGHT="com.moonlight_stream.Moonlight"

errore() { printf '\nErrore: %s\n' "$1" >&2; exit 1; }

scarica() {
  curl -fsSL --retry 3 -o "$2" "$BASE/$1" ||
    errore "non riesco a scaricare $1. Controlla la connessione, oppure la prima versione non è ancora uscita."
}

installa_moonlight() {
  if command -v moonlight >/dev/null || flatpak info "$MOONLIGHT" >/dev/null 2>&1; then
    echo "Moonlight è già installato."
    return
  fi
  if ! command -v flatpak >/dev/null; then
    echo "Manca Moonlight, che serve per lo streaming. Installa Flatpak (sudo apt install flatpak) e ripeti questo comando."
    return
  fi
  echo "Installo Moonlight..."
  flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  flatpak install --user -y flathub "$MOONLIGHT"
}

principale() {
  local automatico=no
  [ "${1:-}" != --avvio-automatico ] || automatico=si
  [ "$(uname -s)" = Linux ] || errore "questo script è per Linux."
  [ "$(uname -m)" = x86_64 ] || errore "per ora serve un processore a 64 bit Intel o AMD."
  [ -z "${SUDO_USER:-}" ] || errore "avvia questo comando senza sudo: SuperExp si installa per il tuo utente."
  command -v curl >/dev/null || errore "manca curl. Installalo con: sudo apt install curl"

  local dati="${XDG_DATA_HOME:-$HOME/.local/share}" configurazione="${XDG_CONFIG_HOME:-$HOME/.config}"
  local casa="$dati/superexp"
  mkdir -p "$casa" "$dati/applications" "$dati/icons/hicolor/scalable/apps"
  # Non locale: serve ancora quando lo script esce e la cartella va tolta.
  # Sta accanto alla destinazione, così lo scambio finale è immediato.
  cartella="$(mktemp -d "$casa/scarico.XXXXXX")"
  trap 'rm -rf "$cartella"' EXIT

  echo "Scarico SuperExp..."
  scarica "$PACCHETTO" "$cartella/$PACCHETTO"
  scarica SHA256SUMS "$cartella/SHA256SUMS"
  grep -E "^[0-9a-f]{64} [ *]$PACCHETTO\$" "$cartella/SHA256SUMS" >"$cartella/impronta" ||
    errore "manca l'impronta del pacchetto. Non installo nulla."
  (cd "$cartella" && sha256sum --check --status impronta) ||
    errore "il pacchetto scaricato non corrisponde all'originale. Non installo nulla."

  echo "Installo SuperExp..."
  tar -xzf "$cartella/$PACCHETTO" -C "$cartella" --no-same-owner
  [ -x "$cartella/superexp/superexp" ] || errore "il pacchetto non è completo. Non installo nulla."
  rm -rf "$casa/precedente"
  [ ! -d "$casa/app" ] || mv "$casa/app" "$casa/precedente"
  mv "$cartella/superexp" "$casa/app"

  cp "$casa/app/superexp.svg" "$dati/icons/hicolor/scalable/apps/$ID.svg"
  cat >"$dati/applications/$ID.desktop" <<FINE
[Desktop Entry]
Type=Application
Name=SuperExp
Comment=I giochi del tuo PC sulla TV
Exec="$casa/app/superexp"
Icon=$ID
Categories=Game;
StartupWMClass=$ID
FINE
  if [ "$automatico" = si ]; then
    mkdir -p "$configurazione/autostart"
    cp "$dati/applications/$ID.desktop" "$configurazione/autostart/$ID.desktop"
  fi
  installa_moonlight
  printf '\nFatto. Apri SuperExp e controlla che il codice sia uguale a quello sul PC da gioco.\n'
}

principale "$@"
