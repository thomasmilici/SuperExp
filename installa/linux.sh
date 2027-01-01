#!/usr/bin/env bash
# Installa il ricevitore SuperExp su Linux a 64 bit, solo per l'utente corrente: non serve la password.
# Con --avvio-automatico SuperExp si apre a ogni accesso. Con --solo-moonlight installa soltanto Moonlight, se manca.
set -euo pipefail

REPO="thomasmilici/SuperExp"
BASE="${SUPEREXP_BASE:-}"
PACCHETTO="superexp-ricevitore-linux-x64.tar.gz"
ID="io.github.thomasmilici.superexp"
MOONLIGHT="com.moonlight_stream.Moonlight"
# Versione provata con SuperExp, con la sua impronta: vanno cambiate insieme.
MOONLIGHT_VERSIONE="${MOONLIGHT_VERSIONE:-6.2.0}"
MOONLIGHT_IMPRONTA="${MOONLIGHT_IMPRONTA:-787b0dcbd42ae90620e76fb8d77d7c441ba6473a91c2d7fc3a0fc2466f992437}"
MOONLIGHT_BASE="${MOONLIGHT_BASE:-https://github.com/moonlight-stream/moonlight-qt/releases/download/v$MOONLIGHT_VERSIONE}"

errore() { printf '\nErrore: %s\n' "$1" >&2; exit 1; }

scarica() {
  curl -fsSL --retry 3 -o "$2" "$BASE/$1" ||
    errore "non riesco a scaricare $1. Controlla la connessione, oppure la prima versione non è ancora uscita."
}

# L'ultima versione definitiva. Finché ci sono solo prove "latest" non esiste, e si prende la prova più recente.
trova_versione() {
  [ -z "$BASE" ] || return 0
  local pagina="https://github.com/$REPO/releases" prova
  BASE="$pagina/latest/download"
  curl -fsSL -o /dev/null "$BASE/SHA256SUMS" 2>/dev/null && return 0
  prova="$(curl -fsSL "https://api.github.com/repos/$REPO/releases?per_page=1" 2>/dev/null | sed -n 's/^ *"tag_name": *"\([^"]*\)".*/\1/p')" || true
  [ -z "$prova" ] || BASE="$pagina/download/$prova"
}

# Moonlight già presente: del sistema, da Flatpak o messo qui da SuperExp.
ha_moonlight() {
  command -v moonlight >/dev/null || flatpak info "$MOONLIGHT" >/dev/null 2>&1 ||
    [ "$(cat "$casa/moonlight/versione" 2>/dev/null)" = "$MOONLIGHT_VERSIONE" ]
}

# Con Flatpak si aggiorna insieme al resto del sistema; senza, si usa il pacchetto ufficiale, aperto nella cartella di SuperExp.
installa_moonlight() {
  if ha_moonlight; then
    echo "Moonlight è già installato."
    return 0
  fi
  echo "Installo Moonlight..."
  if command -v flatpak >/dev/null &&
    flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo &&
    flatpak install --user -y flathub "$MOONLIGHT"; then
    return 0
  fi
  local file="Moonlight-$MOONLIGHT_VERSIONE-x86_64.AppImage"
  curl -fsSL --retry 3 -o "$cartella/$file" "$MOONLIGHT_BASE/$file" || {
    echo "Non riesco a scaricare Moonlight. Controlla la connessione." >&2
    return 1
  }
  echo "$MOONLIGHT_IMPRONTA  $cartella/$file" | sha256sum --check --status || {
    echo "Moonlight scaricato non corrisponde all'originale. Non lo installo." >&2
    return 1
  }
  chmod +x "$cartella/$file" &&
    (cd "$cartella" && "./$file" --appimage-extract >/dev/null) &&
    echo "$MOONLIGHT_VERSIONE" >"$cartella/squashfs-root/versione" &&
    rm -rf "$casa/moonlight" &&
    mv "$cartella/squashfs-root" "$casa/moonlight"
}

principale() {
  local automatico=no solo=no
  for opzione in "$@"; do
    case "$opzione" in
      --avvio-automatico) automatico=si ;;
      --solo-moonlight) solo=si ;;
      *) errore "non conosco l'opzione $opzione." ;;
    esac
  done
  [ "$(uname -s)" = Linux ] || errore "questo script è per Linux."
  [ "$(uname -m)" = x86_64 ] || errore "per ora serve un processore a 64 bit Intel o AMD."
  [ -z "${SUDO_USER:-}" ] || errore "avvia questo comando senza sudo: SuperExp si installa per il tuo utente."
  command -v curl >/dev/null || errore "manca curl. Installalo con: sudo apt install curl"

  local dati="${XDG_DATA_HOME:-$HOME/.local/share}" configurazione="${XDG_CONFIG_HOME:-$HOME/.config}"
  casa="$dati/superexp"
  mkdir -p "$casa" "$dati/applications" "$dati/icons/hicolor/scalable/apps"
  # Non locale: serve ancora quando lo script esce e la cartella va tolta.
  # Sta accanto alla destinazione, così lo scambio finale è immediato.
  cartella="$(mktemp -d "$casa/scarico.XXXXXX")"
  trap 'rm -rf "$cartella"' EXIT

  if [ "$solo" = si ]; then
    installa_moonlight || errore "Moonlight non è stato installato."
    return 0
  fi

  echo "Scarico SuperExp..."
  trova_versione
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
  installa_moonlight || echo "Moonlight non è stato installato: te lo propone SuperExp quando lo apri."
  printf '\nFatto. Apri SuperExp e controlla che il codice sia uguale a quello sul PC da gioco.\n'
}

principale "$@"
