# SuperExp

Console da salotto: ricevitore (Ubuntu, Windows, Android) e trasmettitore (PC da gioco Windows).

- Lavora in italiano. Leggi questo file dopo ogni richiesta di intervento sul codice.
- **Il repository è pubblico.** Mai nomi, indirizzi, percorsi personali o dettagli della rete e del PC di chi lo usa.
- Decisioni: `docs/architettura.md`; ogni decisione importante va scritta lì.
- Stile Steam Deck originale: nessun marchio o risorsa di Valve o Microsoft.
- In streaming passa solo il gioco: desktop, launcher e altri suoni non devono arrivare sulla TV. Unica eccezione: il launcher che chi gioca apre da "Installa giochi".
- Negozi: solo vie ufficiali. SuperExp non entra negli account e non preme pulsanti al posto di chi gioca.
- Il ricevitore si usa per intero con il controller. Una schermata non raggiungibile da controller è un errore.
- Il ricevitore invia solo ID di giochi e launcher noti, mai percorsi o comandi.
- Mai segreti nel repository, nei log o nei pacchetti distribuiti.
- Distingui sempre fatti verificati, ipotesi e prove da fare.

## Trasmettitore

- `trasmettitore/`: .NET 10. `SuperExp.Core` (giochi e sessioni) e `SuperExp.Servizio` (rete e abbinamento) sono senza Windows e hanno i test. `SuperExp.App` è il programma Windows: agente accanto all'orologio, finestra (pagina web interna in `pagina/`), copertura, ponte per Apollo.
- Test: `cd trasmettitore && dotnet test`
- Compilazione per Windows, anche da Linux: `dotnet publish SuperExp.App -c Release -o pubblicato`
- Le operazioni da amministratore stanno solo in `Setup.cs`, che installa anche l'aiutante per le impostazioni di Apollo (`ApolloTuner.cs` e `aiutante/regola-apollo.ps1`: solo ASCII, solo valori di un elenco chiuso). La sua prova vera, `HelperOnWindowsTests`, gira solo su GitHub.
- PC finto con giochi inventati: `dotnet run --project SuperExp.Simulatore -- --conferma`

## Ricevitore

- `ricevitore/`: Flutter. `lib/src/aspetto/` contiene colori, caratteri e componenti (regole nella sezione 22 di `docs/architettura.md`); `lib/src/schermate/` le schermate; il resto è logica.
- Test: `cd ricevitore && flutter analyze && flutter test`. Con il PC finto acceso: `flutter test --run-skipped -t pc`. Per provare anche avvio, chiusura e sospensione: `MOONLIGHT_FINTO=<cartella vuota> PATH=$PWD/test/finto:$PATH` davanti al comando
- In finestra e da tastiera: `flutter run -d linux -- --finestra`. Frecce, Invio (A), Esc (B), X, Y, Q ed E (L1 e R1), M (Menu), P (View: pannello rapido). Nella ricerca le lettere scrivono.
- Pacchetto Linux: `bash ricevitore/pacchetto-linux.sh`
- Android: `bash ricevitore/pacchetto-android.sh`. La parte che parla con Android è in `lib/src/android.dart` e `android/app/src/main/kotlin/`; `android/motore/` è Moonlight per Android (GPL: leggi il suo `LEGGIMI.md` prima di toccarlo). Abbinamento e streaming si provano con il pacchetto release. La chiave di firma sta solo nei segreti di GitHub: senza `SUPEREXP_CHIAVE` il pacchetto è di prova. Su un emulatore: `flutter build apk --release --target-platform android-x64`

## Installazione

- `installa/`: script pubblici per Windows e Linux. Prova: `bash installa/prove/linux_test.sh`
- Apollo e Moonlight si scaricano con versione e impronta fisse, da cambiare insieme dopo una prova: `trasmettitore/SuperExp.App/ApolloSetup.cs`, `installa/moonlight.ps1`, `installa/linux.sh`.
- "Installazione vera" in GitHub Actions li installa e li abbina su un PC Windows temporaneo. Mai provare queste installazioni sul PC di chi lo usa.
- I download in cima al README puntano a una versione precisa, perché `releases/latest` ignora le prove: li aggiorna "Rilascio" con `installa/pacchetti/download.sh`. Non cambiarli a mano.
