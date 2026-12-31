# SuperExp

Console da salotto: ricevitore (Ubuntu, Windows, Android) e trasmettitore (PC da gioco Windows).

- Lavora in italiano. Leggi questo file dopo ogni richiesta di intervento sul codice.
- **Il repository è pubblico.** Mai nomi, indirizzi, percorsi personali o dettagli della rete e del PC di chi lo usa.
- Decisioni: `docs/architettura.md`; ogni decisione importante va scritta lì.
- Stile Steam Deck originale: nessun marchio o risorsa di Valve o Microsoft.
- In streaming passa solo il gioco: desktop, launcher e altri suoni non devono arrivare sulla TV.
- Il ricevitore si usa per intero con il controller. Una schermata non raggiungibile da controller è un errore.
- Il ricevitore invia solo ID di giochi noti, mai percorsi o comandi.
- Mai segreti nel repository, nei log o nei pacchetti distribuiti.
- Distingui sempre fatti verificati, ipotesi e prove da fare.

## Trasmettitore

- `trasmettitore/`: .NET 10. `SuperExp.Core` (giochi e sessioni) e `SuperExp.Servizio` (rete e abbinamento) sono senza Windows e hanno i test. `SuperExp.Prova` è l'eseguibile della Fase 0.
- Test: `cd trasmettitore && dotnet test`
- Compilazione per Windows: `dotnet publish SuperExp.Prova -c Release -r win-x64 --self-contained -p:PublishSingleFile=true`

## Installazione

- `installa/`: script pubblici per Windows e Linux. Prova: `bash installa/prove/linux_test.sh`
