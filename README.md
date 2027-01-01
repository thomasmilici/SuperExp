<img src="assets/logo/superexp-icona.svg" width="96" alt="">

# SuperExp

Scegli un gioco dal divano, giocalo in streaming dal tuo PC. Sulla TV arriva solo il gioco.

**In sviluppo:** non c'è ancora una versione da installare. I comandi qui sotto funzioneranno dalla prima versione.

## Installare il ricevitore

**Ubuntu e Debian**, nel Terminale:

```bash
curl -fsSL https://raw.githubusercontent.com/thomasmilici/SuperExp/main/installa/linux.sh | bash
```

**Windows 10 e 11**, in PowerShell:

```powershell
irm https://raw.githubusercontent.com/thomasmilici/SuperExp/main/installa/windows.ps1 | iex
```

**Android** (telefoni, tablet e TV): dal codice QR nel trasmettitore, pagina "Aggiungi un dispositivo", oppure scarica `superexp-ricevitore-android.apk` dalla pagina delle [versioni](https://github.com/thomasmilici/SuperExp/releases). Non serve installare altro: il motore di [Moonlight](https://github.com/moonlight-stream/moonlight-android) è già dentro.

## Licenze

L'app Android contiene il motore di Moonlight per Android ed è distribuita con licenza GPL versione 3: [testo e modifiche](ricevitore/android/motore/LEGGIMI.md).

## Apollo e Moonlight

Lo streaming passa da [Apollo](https://github.com/ClassicOldSong/Apollo), sul PC da gioco, e da [Moonlight](https://github.com/moonlight-stream/moonlight-qt), sulla TV. Non sono dentro i pacchetti di SuperExp: se mancano, SuperExp li scarica dalle pagine ufficiali, li installa e li collega tra loro. Su Windows serve confermare il permesso di amministratore. Quelli già installati restano come sono.

## Per chi sviluppa

- [Architettura](docs/architettura.md)
- [Regole del progetto](CLAUDE.md)
