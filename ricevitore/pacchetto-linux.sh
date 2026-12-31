#!/usr/bin/env bash
# Crea in ricevitore/build/pacchetto il pacchetto che installa/linux.sh sa installare.
set -euo pipefail
cd "$(dirname "$0")"
flutter build linux --release --dart-define=VERSIONE="${VERSIONE:-}"
uscita=build/pacchetto
rm -rf "$uscita"; mkdir -p "$uscita/superexp"
cp -a build/linux/x64/release/bundle/. "$uscita/superexp/"
cp ../installa/linux.sh "$uscita/superexp/installa.sh"
cp ../assets/logo/superexp-icona.svg "$uscita/superexp/superexp.svg"
tar -czf "$uscita/superexp-ricevitore-linux-x64.tar.gz" -C "$uscita" --owner=0 --group=0 superexp
rm -rf "$uscita/superexp"
(cd "$uscita" && sha256sum superexp-ricevitore-linux-x64.tar.gz >SHA256SUMS)
