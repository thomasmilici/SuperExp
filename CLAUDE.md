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
- Le operazioni da amministratore stanno solo in `Setup.cs`.
- PC finto con giochi inventati: `dotnet run --project SuperExp.Simulatore -- --conferma`

## Ricevitore

- `ricevitore/`: Flutter. `lib/src/aspetto/` contiene colori, caratteri e componenti (regole nella sezione 22 di `docs/architettura.md`); `lib/src/schermate/` le schermate; il resto è logica.
- Test: `cd ricevitore && flutter analyze && flutter test`. Con il PC finto acceso: `flutter test --run-skipped -t pc`. Per provare anche avvio, chiusura e sospensione: `MOONLIGHT_FINTO=1` e nel PATH un comando `moonlight` finto che duri più di 5 secondi
- In finestra e da tastiera: `flutter run -d linux -- --finestra`. Frecce, Invio (A), Esc (B), X, Y, Q ed E (L1 e R1), M (Menu), P (View: pannello rapido). Nella ricerca le lettere scrivono.
- Pacchetto Linux: `bash ricevitore/pacchetto-linux.sh`

## Installazione

- `installa/`: script pubblici per Windows e Linux. Prova: `bash installa/prove/linux_test.sh`
