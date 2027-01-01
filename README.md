<img src="assets/logo/superexp-icona.svg" width="96" alt="">

# SuperExp

Scegli un gioco dal divano, giocalo in streaming dal tuo PC. Sulla TV arriva solo il gioco.

## Scarica

Servono due app: una sul PC con i giochi, una sullo schermo dove vuoi giocare.

<!-- download: i collegamenti li aggiorna il rilascio -->
**Versione 0.1.0-prova.10**

| Dove la installi | App | |
| :-- | :-- | :-- |
| **PC da gioco**<br>Windows 10 e 11 | Trasmettitore | <a href="https://github.com/thomasmilici/SuperExp/releases/download/v0.1.0-prova.10/superexp-trasmettitore-windows-x64.exe"><img src="assets/scarica.svg" width="132" alt="Scarica il trasmettitore per Windows"></a> |
| **Telefono, tablet o TV**<br>Android | Ricevitore | <a href="https://github.com/thomasmilici/SuperExp/releases/download/v0.1.0-prova.10/superexp-ricevitore-android.apk"><img src="assets/scarica.svg" width="132" alt="Scarica il ricevitore per Android"></a> |
| **Mini PC**<br>Windows 10 e 11 | Ricevitore | <a href="https://github.com/thomasmilici/SuperExp/releases/download/v0.1.0-prova.10/superexp-ricevitore-windows-x64.exe"><img src="assets/scarica.svg" width="132" alt="Scarica il ricevitore per Windows"></a> |
| **Mini PC**<br>Ubuntu e Debian | Ricevitore | [Comando da copiare](https://github.com/thomasmilici/SuperExp#mini-pc-con-ubuntu-o-debian) |
<!-- fine download -->

Le versioni con "prova" nel nome sono ancora in sviluppo. Quelle precedenti sono nella pagina delle [versioni](https://github.com/thomasmilici/SuperExp/releases).

### Mini PC con Ubuntu o Debian

Nel Terminale:

```bash
curl -fsSL https://raw.githubusercontent.com/thomasmilici/SuperExp/main/installa/linux.sh | bash
```

### Alla prima installazione

- **Windows** può mostrare un avviso, perché i pacchetti non hanno un certificato a pagamento: scegli "Ulteriori informazioni", poi "Esegui comunque".
- **Android** chiede una volta il permesso di installare app scaricate dal browser. Non serve altro: il motore di [Moonlight](https://github.com/moonlight-stream/moonlight-android) è già dentro.
- Apri SuperExp sui due dispositivi, nella stessa rete, e controlla che mostrino lo stesso codice.

Il ricevitore per Windows si installa anche da PowerShell:

```powershell
irm https://raw.githubusercontent.com/thomasmilici/SuperExp/main/installa/windows.ps1 | iex
```

## Apollo e Moonlight

Lo streaming passa da [Apollo](https://github.com/ClassicOldSong/Apollo), sul PC da gioco, e da [Moonlight](https://github.com/moonlight-stream/moonlight-qt), sulla TV. Su Windows e Linux non sono dentro i pacchetti di SuperExp: se mancano, SuperExp li scarica dalle pagine ufficiali, li installa e li collega tra loro. Su Windows serve confermare il permesso di amministratore. Quelli già installati restano come sono.

## Licenze

L'app Android contiene il motore di Moonlight per Android ed è distribuita con licenza GPL versione 3: [testo e modifiche](ricevitore/android/motore/LEGGIMI.md).

## Per chi sviluppa

- [Architettura](docs/architettura.md)
- [Regole del progetto](CLAUDE.md)
