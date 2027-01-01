#!/usr/bin/env bash
# Crea in ricevitore/build/pacchetto-android il pacchetto per telefoni, tablet e TV.
# NUMERO deve crescere a ogni versione pubblicata: Android rifiuta gli aggiornamenti con un numero più basso.
set -euo pipefail
cd "$(dirname "$0")"
opzioni=()
[[ -z "${VERSIONE:-}" ]] || opzioni+=(--build-name "$VERSIONE" --dart-define=VERSIONE="$VERSIONE")
[[ -z "${NUMERO:-}" ]] || opzioni+=(--build-number "$NUMERO")
flutter build apk --release --target-platform android-arm,android-arm64 "${opzioni[@]}"
uscita=build/pacchetto-android
rm -rf "$uscita"; mkdir -p "$uscita"
cp build/app/outputs/flutter-apk/app-release.apk "$uscita/superexp-ricevitore-android.apk"
