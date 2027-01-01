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

**Android** (telefoni, tablet e TV): dal codice QR nel trasmettitore, pagina "Aggiungi un dispositivo", oppure scarica `superexp-ricevitore-android.apk` dalla pagina delle [versioni](https://github.com/thomasmilici/SuperExp/releases). Serve anche Moonlight, gratuito: lo installa SuperExp, che poi spiega come abbinarlo.

## Per chi sviluppa

- [Architettura](docs/architettura.md)
- [Regole del progetto](CLAUDE.md)
