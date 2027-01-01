# SuperExp: architettura

Versione 0.3, 31/12/2026.
Legenda: **[V]** verificato nelle fonti, **[P]** da provare sull'hardware, **[D]** decisione proposta.

## 1. Sintesi

SuperExp è fatto di due app. Il **ricevitore** (Ubuntu, Windows, Android) è la console: gira in locale, mostra la libreria e risponde subito anche a PC spento. Il **trasmettitore** (Windows) sta sul PC da gioco: legge i giochi installati, li avvia e prepara Apollo. In streaming passa solo il gioco, con Moonlight.

Il punto delicato è l'avvio. Si registra in Apollo **una sola app, "SuperExp"**, che esegue un piccolo programma ponte. Il ponte chiede al trasmettitore quale gioco avviare e resta vivo finché il gioco è aperto: così Apollo sa quando la sessione è finita, anche se il gioco parte da un launcher.

## 2. Componenti e flusso

```mermaid
sequenceDiagram
  participant R as Ricevitore
  participant T as Trasmettitore
  participant A as Apollo
  participant P as Ponte
  R->>T: avvia gioco (ID noto)
  T->>T: controlla ID, prenota l'avvio
  T-->>R: pronto per lo streaming
  R->>A: Moonlight apre l'app "SuperExp"
  A->>P: crea lo schermo virtuale e lancia il ponte
  P->>T: quale gioco?
  T->>T: copre lo schermo con l'attesa SuperExp, avvia il gioco
  T-->>R: gioco in primo piano
  Note over P: resta vivo finché il gioco è aperto
  P-->>A: gioco chiuso, il ponte termina
  A-->>R: sessione finita, si torna alla Home
```

Lo schermo virtuale nasce quando parte lo streaming **[V]**, quindi il gioco si avvia dopo il collegamento. Per non mostrare il desktop, il trasmettitore tiene una schermata di attesa sopra a tutto finché il gioco non è davanti **[P]**.

## 3. Tecnologie **[D]**

| Parte | Scelta | Perché | Scartate |
| --- | --- | --- | --- |
| Ricevitore | Flutter | Un solo codice per Ubuntu, Windows e Android; disegna da sé, senza browser | Tauri: la libreria per controller su cui si appoggia non copre Android **[V]**. Electron: niente Android, più memoria |
| Controller | Pacchetto Flutter con supporto ai tre sistemi | Ne esistono diversi **[V]**; la qualità su Linux va misurata **[P]** | Codice nativo per ogni sistema: solo come riserva |
| Trasmettitore | C# / .NET LTS | Accesso diretto a sessioni, energia, processi e servizi di Windows | Node, Python: più fragili per servizi e sessioni |
| Streaming | Moonlight e Apollo installati a parte, usati come processi esterni | Meno codice da mantenere, aggiornamenti indipendenti | Incorporare Moonlight: troppo per la prima versione |

## 4. Struttura interna

**Ricevitore:** interfaccia · stato (una sola macchina a stati) · cache (catalogo e copertine) · rete · Wake-on-LAN · avvio di Moonlight (un modulo per sistema) · aggiornamenti.

**Trasmettitore:**

- *Agente*, nella sessione utente, senza privilegi elevati: rete, catalogo, avvio giochi, blocco sessione, icona e finestra.
- *Ponte*, lanciato da Apollo.
- *Aiutante con privilegi*, solo per installare, scrivere la voce in Apollo e aggiornare.
- *Adattatori*, uno per launcher e uno per lo streaming (Apollo oggi, Sunshine domani).

## 5. Protocollo

HTTPS sulla rete locale, porta 47811, certificato del trasmettitore fissato al momento dell'abbinamento. Versione nel percorso (`/v1`). Si accettano solo indirizzi di rete privata.

**Scoperta:** il ricevitore manda in broadcast UDP `superexp?1` alla porta 47810 e il PC risponde `{app, port, name}`. Rispetto a mDNS **[D]**: niente librerie e niente conflitti con i servizi già attivi sulle due macchine. La risposta non prova l'identità del PC: quella la dà il certificato. Riserva da aggiungere: indirizzo scritto a mano.

**Abbinamento:** ricevitore e PC mostrano lo stesso codice di 6 cifre; l'utente controlla che sia uguale e conferma sul PC. Non c'è nulla da scrivere, quindi basta il controller. È il confronto numerico già usato dal Bluetooth:

1. il ricevitore invia l'impronta di un proprio numero casuale, senza mostrarlo;
2. il PC risponde con il suo numero casuale;
3. il ricevitore mostra il proprio, il PC controlla che corrisponda all'impronta;
4. entrambi calcolano il codice dai due numeri e dal certificato del PC.

Chi si mettesse in mezzo avrebbe un certificato diverso e i due codici non coinciderebbero: gli resta una possibilità su un milione. Si accettano richieste solo con la pagina "Aggiungi un dispositivo" aperta, una alla volta, per 2 minuti. Alla conferma il ricevitore ritira un token casuale di 256 bit, revocabile; il PC ne conserva solo l'impronta. Rispetto a uno scambio PAKE **[D]**: stessa protezione senza una libreria crittografica in più da trovare sia per .NET sia per Dart.

La connessione è cifrata, con certificato fissato e token, quindi non servono altri controlli contro le ripetizioni.

| Metodo | Percorso | Richiesta | Risposta | Tempo massimo |
| --- | --- | --- | --- | --- |
| GET | `/v1/health` | nessuna, senza token | `{app, protocol}` | 2 s |
| POST | `/v1/pair/start` | `{name, commitment}`, senza token | `{id, nonce}` | 5 s |
| POST | `/v1/pair/reveal` | `{id, nonce}`, senza token | nessuna | 5 s |
| POST | `/v1/pair/collect` | `{id}`, senza token | `{token}`, oppure 202 finché manca la conferma | 5 s |
| GET | `/v1/status` | nessuna | `{running}`: gioco aperto sul PC, se c'è | 10 s |
| POST | `/v1/library/sync` | `{revision}` | `{revision, games[]}`; `games` è `null` se nulla è cambiato | 10 s |
| GET | `/v1/launchers` | nessuna | `{launchers[] {id, name, usesPad}}` | 10 s |
| POST | `/v1/store/sync` | `{revision}` | `{revision, games[] {id, title, launcher, game, cover, size, description}}`, con `games` vuoto se nulla è cambiato | 10 s |
| GET | `/v1/store/artwork/{cover}` | nessuna | la locandina, che il PC scarica la prima volta che qualcuno la guarda | 10 s |
| GET | `/v1/artwork/{hash}` | nessuna | immagine | 10 s |
| POST | `/v1/launch` | `{id, game?}`: un gioco, oppure un launcher ed eventualmente il gioco di cui aprire la pagina | nessuna: è prenotato per 60 s | 10 s |
| POST | `/v1/close` | `{id}` | nessuna: il PC comincia a chiudere il gioco; 409 se ne è aperto un altro | 10 s |
| POST | `/v1/uninstall` | `{id}` | nessuna: il PC comincia a disinstallare; 404 se non lo sa fare da solo, 409 se il gioco è aperto | 10 s |
| POST | `/v1/sleep` | nessuna | nessuna: il PC si sospende dopo un secondo | 10 s |

**Avvio.** Apollo ha una sola voce, "SuperExp", che lancia il ponte. Il ricevitore prenota il gioco e apre lo streaming; Apollo avvia il ponte, il ponte ritira la prenotazione dall'agente e apre il gioco. Così le voci di Apollo non vanno riscritte a ogni gioco e dalla rete non arriva mai un comando.

Il ponte e l'agente si parlano su un canale locale riservato allo stesso utente. La partita la conduce l'agente: se Apollo chiude il ponte, il gioco resta aperto e i ricevitori lo vedono ancora in corso.

**Chiusura.** L'agente chiede alla finestra del gioco di chiudersi, come la X; se dopo 10 secondi è ancora lì la chiude lui, e quello che non era salvato si perde. Il ricevitore lo scrive accanto alla voce e guarda `/v1/status` finché il gioco non sparisce, al massimo 30 secondi. Provata con il PC finto **[V]**, non ancora con un gioco vero **[P]**.

**Sospensione.** Il gioco resta in memoria. La richiesta è provata con il PC finto **[V]**, la sospensione su Windows no **[P]**. Il risveglio dalla TV non c'è ancora (sezione 9): le schermate dicono che il PC si risveglia dal PC.

Da aggiungere: risveglio dalla rete.

La libreria viaggia sempre intera: anche con centinaia di giochi sono poche centinaia di KB, e un gioco rimosso sparisce da sé. La revisione è l'impronta del contenuto. Le immagini si chiedono una volta sola, perché il nome è l'impronta del file.

**Eventi** (non ancora presenti, per ora il ricevitore chiede `/v1/status`): `host.ready`, `library.sync.started`, `library.sync.completed`, `game.launching`, `game.needsAttention`, `game.ready`, `game.exited {reason: normal|crash}`, `host.error`, `host.shuttingDown`, `update.available`. Heartbeat ogni 5 s; tre mancati significano scollegato.

**Errori:** `{code, message, retryable}` con codici `unauthorized`, `unknown_game`, `already_running`, `pc_in_use`, `launcher_attention`, `launch_timeout`, `stream_unavailable`, `protocol_mismatch`.

## 6. Dati di un gioco

`id`, `launcher` (il launcher che si può aprire per quel gioco), `removable` (SuperExp lo disinstalla da solo), `launcherGameId`, `title`, `sortTitle`, `installed`, `artwork[] {kind, hash}`, `lastPlayedAt`, `playtimeMinutes`, `addedAt`, `updatedAt`, `revision`.

`info` (facoltativo): `description`, `developers[]`, `publishers[]`, `genres[]`, `releaseDate`, `metacritic`. Un dato assente resta assente.

`installPath` e `launchTarget` restano sul PC e non escono mai. `favorite`, `hidden` e la posizione in "Gioca dopo" appartengono al ricevitore. L'`id` deriva da launcher più identificativo del launcher, quindi resta uguale dopo una reinstallazione.

## 7. Launcher

Fonti da confermare una per una **[P]**.

| Launcher | Fonte | Avvio | Punto debole |
| --- | --- | --- | --- |
| Steam (prima versione) | `libraryfolders.vdf`, `appmanifest_*.acf` | `steam://rungameid/ID` | Aggiornamenti in attesa, finestre di scelta |
| Epic | manifest `.item` in `ProgramData\Epic\EpicGamesLauncher\Data\Manifests` **[V]** | `com.epicgames.launcher://apps/spazio%3Aoggetto%3Aapp?action=launch&silent=true` **[P]** | Launcher non collegato |
| App EA | cartelle dalle voci di disinstallazione di EA nel registro, poi `__Installer\installerdata.xml` del gioco **[V]** | `origin2://game/launch/?offerIds=contentID` **[P]** | L'elenco dell'app EA è cifrato e non si usa |
| Xbox | pacchetti dell'utente che contengono `MicrosoftGame.config` | `shell:AppsFolder\famiglia!app` | La cartella cambia a ogni aggiornamento: i processi si riconoscono dalla famiglia del pacchetto |
| Ubisoft Connect | `HKLM\SOFTWARE\Ubisoft\Launcher\Installs` (32 bit) **[P]** | `uplay://launch/numero/0` **[P]** | Nessun gioco installato su cui provarlo |
| GOG | programmi di Windows (`numero_is1`) e `goggame-numero.info` nella cartella **[P]** | Galaxy, se c'è; altrimenti il programma del gioco **[P]** | Come sopra |
| Battle.net | programmi di Windows, `--uid=` nel comando per disinstallare **[P]** | `Battle.net.exe --exec="launch CODICE"` **[P]** | Battle.net deve essere già aperto: lo apre SuperExp. Un gioco fuori dall'elenco dei codici apre la sua pagina, dove premere Gioca |
| Rockstar | programmi di Windows, `-uninstall=` **[P]** | `Launcher.exe -launchTitleInFolder "cartella"` **[P]** | Come Ubisoft |
| Riot | programmi di Windows, `--uninstall-product=` **[P]** | `RiotClientServices.exe --launch-product=… --launch-patchline=…` **[P]** | Come Ubisoft |
| Amazon | programmi di Windows, `Amazon Game Remover.exe -m Game -p` **[P]** | `amazon-games://play/…` **[P]** | Come Ubisoft |
| Manuali | `manuali.json`, scritto dalla finestra del trasmettitore | il programma scelto sul PC | Nessuno dal ricevitore: dalla rete non si aggiunge niente |

Le fonti dei launcher che non abbiamo potuto provare vengono dal codice pubblico di Playnite e di GLC.

**Regole comuni.** L'identificativo è il nome del launcher più quello del gioco, per esempio `ea:contentID` o `epic:AppName`. I processi si riconoscono dalla cartella del gioco, come per Steam. Un identificativo con caratteri che cambierebbero il comando si scarta, e un intero disco non vale come cartella di un gioco: chiudendo il gioco si chiuderebbero tutti i programmi di quel disco. Un gioco che compare in due launcher con la stessa cartella si mostra una volta sola, con il launcher da cui viene. Di Epic si ignorano aggiunte, motori, plugin e installazioni a metà.

### Sfogliare, installare e disinstallare

**Decisione [D], scelta da chi usa SuperExp:** solo vie ufficiali. SuperExp non entra negli account dei negozi e non preme pulsanti al posto di chi gioca: apre il launcher sulla TV, e lì si sfoglia, si installa e si conferma. Vale per ogni launcher, compresi quelli che non conosciamo, perché non dipende da come il negozio è fatto dentro.

**Trovare i launcher.** Ogni launcher registra in Windows il programma che apre i suoi indirizzi: si parte da lì, perché tra i programmi installati qualcuno compare due volte o senza cartella. Chi non registra indirizzi si cerca tra i programmi installati. L'app Xbox si trova dal suo pacchetto. Gli altri si aggiungono a mano dalla finestra del trasmettitore (`launcher.json`), mai dalla rete.

| Launcher | Come si trova | Come si apre |
| --- | --- | --- |
| Steam | indirizzi `steam:` **[V]** | `steam://open/bigpicture`, già fatto per il controller **[P]** |
| Xbox e Game Pass | pacchetto `Microsoft.GamingApp` **[V]** | la sua applicazione **[P]** |
| Epic, EA, Ubisoft, GOG | indirizzi `com.epicgames.launcher:`, `origin2:`, `uplay:`, `goggalaxy:` **[V]** | il programma stesso **[P]** |
| Battle.net, Rockstar, Riot, Amazon, itch.io | indirizzi o programmi installati **[P]** | il programma stesso **[P]** |

**La sessione di un launcher** passa dal ponte come un gioco, ma con regole sue:

- è aperto solo se ha una finestra, perché molti restano accesi accanto all'orologio;
- i giochi dentro la cartella del launcher non contano come launcher;
- finisce quando si chiude la finestra o lo streaming si ferma per più di 3 secondi. La finestra si riduce a icona e il launcher resta acceso, così i download continuano;
- se da lì si avvia un gioco conosciuto, la sessione passa al gioco e all'uscita il ricevitore lo trova aperto **[P]**;
- dopo un passaggio in un launcher i giochi si cercano ogni minuto per tre ore, invece che ogni dieci minuti.

**Disinstallare.** I giochi Xbox li toglie Windows, per il solo utente del PC, dopo la conferma sulla TV **[P]**. Per Steam si apre `steam://uninstall/ID`, lo stesso comando che Steam registra in Windows **[V]**, e per GOG la pagina del gioco **[P]**. Per gli altri si apre il launcher.

**Il catalogo dentro SuperExp.** Dove una via pubblica esiste, i giochi da installare si sfogliano sulla TV senza aprire il negozio. L'installazione passa comunque dal launcher, che si apre sulla pagina giusta.

| Catalogo | Da dove viene | Per installare |
| --- | --- | --- |
| Game Pass per PC, con EA Play | elenco pubblico `catalog.gamepass.com/sigls/v2`, schede da `displaycatalog.mp.microsoft.com`; nessuna chiave. 602 giochi il 1 gennaio 2027 **[V]** | `msxbox://game/?productId=ID` **[P]** |
| Giochi posseduti su Steam | `IPlayerService/GetOwnedGames`, con la chiave personale che chi gioca crea sul sito di Steam **[P]** | `steam://install/ID` **[P]** |

- Gli identificativi del catalogo cominciano con `negozio:`. Il PC accetta solo quelli che ha pubblicato, e solo con il loro launcher.
- Gli elenchi valgono un giorno e non si chiedono durante una partita. Se un negozio non risponde resta quello di prima e si riprova dopo un'ora. Gli indirizzi di Game Pass non sono documentati e possono cambiare.
- Molte edizioni sono raccolte senza un pacchetto proprio: si guarda il gioco che contengono. Così un gioco già installato si riconosce dal pacchetto, e in mancanza dal titolo **[V]** sui dati, **[P]** su un PC.
- La chiave di Steam si inserisce solo nella finestra del PC e si prova prima di salvarla. Sta in `steam.chiave`, cifrata da Windows per quell'utente. Non passa dalla rete di casa e non finisce nei registri.

**Limiti noti.** Le richieste di amministratore di Windows si confermano dal PC. Il primo accesso conviene farlo dal PC: qualche negozio lo apre nel browser, che sulla TV non si vede.

**Un elenco unico.** GOG Galaxy può riunire i giochi posseduti in più negozi e li scrive in un archivio sul PC: SuperExp potrà leggerlo, senza toccare gli account, per chi lo usa già **[P]**. Solo Epic e Xbox hanno un collegamento ufficiale, gli altri sono della comunità. Non sostituisce i launcher, perché per installare si passa comunque da loro.

## 8. Moonlight e Apollo

- **PC e Ubuntu:** `moonlight stream <host> SuperExp` con risoluzione, fps, bitrate e HDR **[V]**. **Non** si usa `--quit-after`, perché chiuderebbe il gioco a ogni uscita.
- **Android:** Moonlight espone un'attività richiamabile da altre app con identificativo del PC e dell'app **[V]**. Il ritorno automatico alla nostra app va provato **[P]**.
- **Uscita:** Start + Select + L1 + R1 è già in Moonlight **[V]**; il gioco resta aperto e riaprendo la stessa app si riprende **[P]**.
- **Fine sessione:** Apollo segue il processo avviato e ne ha le opzioni (`auto-detach`, `wait-all`, `exit-timeout`) **[V]**. Il ponte deve vivere più di 5 secondi, altrimenti Apollo lo considera staccato **[V]**. La voce "SuperExp" va registrata con `wait-all: false`: se Steam venisse aperto dal ponte, Apollo aspetterebbe anche la sua chiusura **[P]**.
- **Scarto rispetto alle alternative:** una voce per ogni gioco obbliga a riscrivere `apps.json` a ogni sincronizzazione; avviare il gioco prima dello streaming lo fa nascere sullo schermo sbagliato.

## 9. Accensione, accesso e blocco

Il Wake-on-LAN richiede Ethernet, funzione attiva nel BIOS e avvio rapido di Windows disattivato. Dal PC spento dipende dall'hardware **[P]**.

L'accesso automatico è facoltativo e lo attiva l'utente con lo strumento Microsoft Autologon: SuperExp non vede e non salva la password. **Compromesso:** chi ha in mano il PC può arrivare alla sessione per i secondi prima del blocco, e la password è conservata in Windows in forma recuperabile da un amministratore. L'alternativa è lasciare il PC in sospensione, con la sessione già aperta e senza richiesta di password al risveglio.

Blocco: 15 secondi dall'inizio della sessione, regolabili da 10 a 120. Vale solo dopo un avvio o un risveglio, mai a sessione già in uso. Dopo uno sblocco con PIN non riparte. Se l'agente si interrompe, un'attività di Windows blocca la sessione comunque.

## 10. Stati

**Ricevitore:** `avvio → home (cache) → sveglia → attesa → stretta di mano → sincronizzazione → pronto → preparazione → streaming → ritorno → pronto`.

| Stato | Tempo massimo | Se fallisce |
| --- | --- | --- |
| sveglia + attesa | 90 s, pacchetto ripetuto ogni 5 s | `non raggiungibile`, libreria consultabile, "Riprova" |
| stretta di mano | 3 s, 3 tentativi | nuovo abbinamento se il token è revocato |
| sincronizzazione | 30 s | si resta sulla cache |
| preparazione | 120 s | `serve attenzione` o annulla |
| streaming | nessuno | si chiede al PC se il gioco è vivo: schermata di ritorno oppure Home |

**Ritorno dal gioco.** Se quando finisce lo streaming il gioco è ancora aperto si sceglie tra Riprendi, Lascia aperto, Chiudi il gioco e Sospendi il PC. Se intanto il gioco si chiude la schermata sparisce da sola. Chi lo lascia aperto la ritrova dal pannello rapido.

**PC:** `avvio → attesa console → (bloccato) → pronto → prenotato → avvio gioco → in gioco → scollegato (gioco aperto) → chiusura → pronto`. La prenotazione scade dopo 60 secondi.

## 11. Sicurezza

Ascolto solo sulla rete privata, regola firewall limitata alla sottorete. Nessun percorso o comando accettato dalla rete, solo ID presenti nel catalogo. Token conservati con DPAPI su Windows, Keystore su Android, Secret Service su Ubuntu. Log senza token, codici o password. Un interruttore spegne in un colpo il controllo remoto.

Il ricevitore conserva il token in un file leggibile solo dal suo utente. Il portachiavi di sistema **[D]** non va bene su una console che entra da sola: chiederebbe la password a ogni avvio. Il token vale solo per questo PC, solo in rete locale, e si revoca dal trasmettitore.

**Permesso di amministratore.** Serve una volta sola, con "Prepara questo PC": regole del firewall limitate alla rete locale (la rete di casa è spesso segnata come pubblica, quindi il limite non può essere il profilo), voce "SuperExp" in Apollo con copia del file precedente, avvio di Apollo.

**Finestra del trasmettitore [D].** È una pagina dentro il programma, mostrata con WebView2: non carica nulla da Internet e può chiedere solo una lista chiusa di comandi. Senza WebView2 il servizio funziona lo stesso.

## 12. Errori e recupero

Moonlight è un processo figlio sorvegliato: se si chiude, il ricevitore torna davanti in ogni caso. Al riavvio entrambe le app ricostruiscono lo stato da ciò che trovano (gioco in esecuzione, sessione aperta), non da ciò che ricordano. Ogni messaggio dice cosa è successo e cosa fare.

## 13. Aggiornamenti

1. Dalla pagina Actions, "Rilascio", si scrive il numero di versione: GitHub compila gli installer Windows e il pacchetto Linux e li mette in una Release pubblica con `SHA256SUMS`. Le versioni con un trattino, come `0.1.0-prova.1`, sono prove: le app non le propongono.
2. Ogni app controlla le Release all'avvio e una volta al giorno, senza chiavi di accesso, e avvisa con un numero di versione e le novità.
3. Prima di installare controlla l'impronta in `SHA256SUMS`, scaricata da GitHub in HTTPS. **Da aggiungere:** firma dei pacchetti con una chiave conservata solo nei segreti di GitHub Actions; fino ad allora chi controlla il repository controlla anche gli aggiornamenti.
4. Trasmettitore e ricevitori propongono di aggiornarsi insieme. Mai con un gioco aperto.
5. Si conserva la versione precedente per tornare indietro.

Android chiede sempre conferma per installare fuori dal Play Store. Su Linux il ricevitore si installa nella cartella dell'utente **[D]**: non chiede password né all'installazione né agli aggiornamenti, e la versione precedente resta accanto. Senza certificato a pagamento, Windows può mostrare l'avviso SmartScreen alla prima installazione.

Le due app dichiarano la versione del protocollo: con versioni diverse ma compatibili funzionano, altrimenti propongono l'aggiornamento.

## 14. Fasi

- **Fase 0, prove:** ponte in Apollo, uscita e ripresa, schermata di attesa, risveglio, controller in Flutter su Ubuntu, ritorno da Moonlight su Android.
- **Fase 1, prima versione:** ricevitore Windows e Ubuntu, trasmettitore, Steam, abbinamento, cache, avvio, ritorno, energia, avviso aggiornamenti.
- **Fase 2:** Android, altri launcher, giochi manuali, preferiti e ricerca completi.
- **Fase 3:** avvio diretto in console su Ubuntu, impostazioni per gioco, più controller, Sunshine.

## 15. Prove sull'hardware

| Prova | Riesce se |
| --- | --- |
| Risveglio da sospensione, ibernazione, spento | Il PC risponde entro 90 s, 5 volte su 5 |
| Ponte con un gioco Steam | Chiudendo il gioco, Moonlight si chiude da solo entro 5 s |
| Schermata di attesa | Il desktop non si vede mai, 10 avvii su 10 |
| Uscita e ripresa | Stesso gioco nello stesso punto |
| Blocco sessione | Senza console, la sessione si blocca entro il tempo scelto |
| Launcher sulla TV | Ognuno si apre a tutto schermo, si sfoglia e si scrive con il controller, e all'uscita il desktop non si vede |
| Download e ritorno | Lasciato il launcher il download continua, e il gioco compare nella libreria entro un minuto dalla fine |
| Installare dal catalogo | Da Game Pass e da Steam il launcher si apre sulla pagina del gioco scelto, e il gioco installato risulta già sul PC |
| Disinstallare | Un gioco Xbox sparisce dalla libreria; per Steam compare la richiesta di conferma |

Con ricevitore e trasmettitore sullo stesso PC si provano abbinamento, libreria e comandi. Lo streaming vero richiede un secondo dispositivo.

Prima prova riuscita, senza streaming, con un gioco Xbox: avvio, attesa coperta, riconoscimento e chiusura **[V]**. Dal vivo la finestra dei servizi Xbox e quella di caricamento restano sotto la copertura. Il gioco lascia il primo piano circa un secondo prima di chiudersi: la copertura deve quindi tornare appena succede, non dopo un'attesa.

Quando il gioco finisce la copertura resta finché Apollo non ha chiuso la sessione, al massimo 15 s. SuperExp capisce se qualcuno sta guardando dalle porte UDP che Apollo apre solo durante lo streaming **[V]**. Se la TV si scollega e il gioco resta aperto, la copertura sparisce: chi torna alla scrivania ritrova il suo PC.

**Il gioco va portato davanti.** Windows non dà il primo piano a un programma che nessuno ha aperto dalla scrivania: nella prima prova in streaming il gioco era pieno schermo ma dietro a un'altra finestra, e la TV restava sulla copertura **[V]**. Finché qualcuno guarda dalla TV, SuperExp porta davanti il gioco e riprova ogni secondo. Per averne il permesso invia un evento di input vuoto, che non muove e non preme nulla. Se la TV non sta guardando non tocca le finestre.

## 16. Rischi

- **Apollo:** l'autore annuncia che col tempo non sarà più compatibile con Moonlight e Sunshine originali **[V]**. Risposta: adattatore separato, versione tenuta ferma finché funziona, Sunshine come uscita.
- **Schermata di attesa sopra al gioco:** può interferire con giochi a schermo intero esclusivo. Riserva: mostrarla solo finché esiste una finestra del gioco.
- **Anti-cheat:** SuperExp non entra mai nei processi dei giochi, li osserva soltanto.
- **Audio:** mixer virtuali come SteelSeries Sonar possono spostare il suono lontano dall'uscita catturata da Apollo. La prima versione non li gestisce.

## 17. Tutto da controller

Dopo l'installazione, il ricevitore si usa dall'inizio alla fine senza mouse e tastiera.

- Ogni schermata ha un elemento selezionato sempre visibile. Croce e levetta sinistra muovono, **A** conferma, **B** torna indietro, **X** e **Y** sono scritti in basso, **Menu** apre il menu, **LB/RB** cambiano zona, **View** (Select) apre il pannello rapido: stato del PC, tempo giocato nella settimana, qualità, HDR e sospensione.
- Testo e codici si inseriscono con la tastiera su schermo di SuperExp, compreso il codice di abbinamento. La ricerca usa questa tastiera: **X** cancella, **Y** mette lo spazio, **RB** passa ai giochi trovati e **LB** torna a scrivere. Accenti e maiuscole non contano.
- Se il controller si scollega durante l'uso, la console lo dice e riprende dallo stesso punto quando torna.
- Nei launcher fatti per il mouse il controller diventa puntatore e tastiera: levetta sinistra muove, **A** fa clic, levetta destra scorre, **B** vale Esc, **LB** torna alla pagina prima, **Y** apre la tastiera su schermo, la levetta premuta accende e spegne il puntatore. Steam e Xbox leggono già il controller, quindi lì parte spento. Lavora sul PC e solo con il launcher davanti: mai sul desktop, mai dentro un gioco. La tastiera è di SuperExp perché quella di Windows accetta solo un mouse vero. Legge il controller con XInput: se Apollo ne crea uno di tipo PlayStation serve il puntatore di Moonlight, tenendo premuto Start **[P]**.
- Se un launcher chiede qualcosa durante l'avvio di un gioco, "Mostra sulla TV" lascia muovere il puntatore con il controller: Moonlight offre già questa modalità **[V]**, la comodità va provata **[P]**.
- **Restano fuori:** prima installazione, consensi di amministratore di Windows e blocco con PIN del PC. Windows li protegge apposta.

Verifica: un test automatico percorre ogni schermata usando solo eventi del controller e fallisce se un comando non è raggiungibile.

## 18. Sulla TV solo il gioco

Apollo trasmette uno schermo, non una singola finestra **[V]**. Il risultato si ottiene così:

1. Il gioco gira su uno schermo virtuale dedicato, creato per la sessione.
2. Una copertura SuperExp nasconde tutto finché il gioco non è davanti, e torna dopo un secondo se davanti compare altro.
3. La copertura si toglie solo con "Mostra sulla TV", scelto da chi gioca. L'unica eccezione è un launcher aperto apposta da "Installa giochi": si vede solo la sua finestra, a tutto schermo, e se davanti compare altro la copertura torna.
4. Durante la sessione si attiva "Non disturbare" di Windows, se esiste un modo supportato per farlo **[P]**. Una notifica può comparire sopra il gioco: è il limite noto.
5. **Audio:** Apollo cattura un'uscita audio intera, quindi si sentirebbero anche altri programmi, come Discord. Il trasmettitore li silenzia per la durata della sessione e poi ripristina i volumi **[P]**. Si può disattivare per chi vuole la chat vocale.

## 19. Qualità dello streaming

Un menu con quattro profili e una pagina Avanzate. Si salva per dispositivo e vale dal gioco successivo.

| Profilo | Risoluzione | Fps | Banda | Quando |
| --- | --- | --- | --- | --- |
| Automatica | come lo schermo, fino a 4K | 60 | calcolata, entro il 70% della rete misurata | Predefinito |
| Reattiva | 1080p | 120 | 28 Mbps | Sparatutto, corse |
| Bilanciata | 1440p | 60 | 40 Mbps | Uso generale |
| Massima | 4K | 60 | 80 Mbps | Giochi lenti e scenografici |

Le bande seguono la formula predefinita di Moonlight **[V]**. Un profilo oltre le capacità dello schermo si riduce da solo e lo dice.

**Come fa da tramite.** Risoluzione, fps, banda, codec, HDR e audio li chiede il ricevitore a ogni sessione, tramite Moonlight, sia con Apollo sia con Sunshine **[V]**. La differenza è lo schermo:

- **Apollo** crea lo schermo virtuale alla misura richiesta.
- **Sunshine** adatta uno schermo esistente con le opzioni `dd_*` **[V]**, che l'adattatore imposta una volta sola.

**Pagina Avanzate.** Risoluzione, fotogrammi, banda, formato video, HDR, audio e prestazioni a schermo. Le prime tre partono "dal profilo"; scegliere un profilo le riporta lì, **X** ripristina tutto. Risoluzione e fotogrammi non superano mai quelli dello schermo. SuperExp passa a Moonlight ogni scelta a ogni avvio, quindi queste valgono più di quelle salvate in Moonlight; le opzioni sono verificate nel codice di Moonlight 6.1 e 6.2 **[V]**. HDR, AV1 e audio 5.1 o 7.1 vanno provati con TV e impianto veri **[P]**.

Le impostazioni interne dell'encoder (preset NVENC) restano quelle consigliate e non compaiono nel menu: sono comuni a tutti i dispositivi. **"Prova la rete"** misura la velocità tra PC e console e propone il profilo adatto.

## 20. Aggiungere un dispositivo

Il trasmettitore ha una pagina "Aggiungi un dispositivo" con tre schede.

- **Android:** un codice QR porta all'APK dell'ultima Release. Il telefono chiede una volta il permesso di installare da fuori Play Store.
- **Windows** e **Linux:** un comando da copiare, con i passaggi numerati. Gli script sono in `installa/`: scaricano l'ultima Release, ne controllano l'impronta con `SHA256SUMS` e installano Moonlight se manca.

Dopo l'installazione la stessa pagina mostra il codice per l'abbinamento, da confrontare con quello sulla TV. L'impronta protegge da download rovinati; chi controlla il repository controlla anche gli script, quindi l'accesso a GitHub va protetto con la verifica in due passaggi.

**iPhone e iPad** non sono previsti nella prima versione: Apple non permette di installare da un QR senza App Store o TestFlight, che richiedono un account sviluppatore a pagamento.

## 21. Home, locandine e schede dei giochi

**Home.** In grande l'ultimo gioco giocato (`lastPlayedAt` più recente), già selezionato: premendo A parte. Il pulsante dice "Gioca"; se il gioco è ancora aperto sul PC dice "Riprendi". Sotto ci sono tre schede, che si cambiano con L1 e R1: "Gioca dopo", "Tutti", "Preferiti". Se "Gioca dopo" è vuota, si parte da "Tutti".

**Gioca dopo.** È una fila ordinata. Y aggiunge o toglie il gioco selezionato, da Opzioni si cambia posizione. Nella prima versione ogni ricevitore tiene la propria fila. Un gioco disinstallato dal PC sparisce dalla fila.

**Sincronizzazione.** Prima arrivano i titoli, subito utilizzabili, poi le locandine una alla volta. Finché la locandina manca si vede un riquadro con il titolo. Il ricevitore conserva tutto e lo mostra anche a PC spento.

| Dato | Steam | App Xbox |
| --- | --- | --- |
| Locandina e sfondo | Subito le immagini già sul PC, in `appcache/librarycache`; poi quelle grandi del negozio (`IStoreBrowseService/GetItems`, 600x900 e 3840x1240) | Catalogo Microsoft (`displaycatalog.mp.microsoft.com`), cercato con la famiglia del pacchetto: fino a 1200x1800 e 2560x1440 |
| Logo | Solo quello già sul PC | Nessuno |
| Sviluppatore, editore, generi, uscita, descrizione | `store.steampowered.com/api/appdetails` | Lo stesso catalogo; i generi sono in inglese e si traducono qui |
| Metacritic | `appdetails` | Il catalogo non lo ha: si prende da Steam se c'è lo stesso gioco, altrimenti la riga non compare |

- Nessuna di queste fonti chiede una chiave **[V]**. Nessuna è documentata: può cambiare, e ogni problema vale "dato mancante". Il gioco resta visibile e avviabile.
- Il gioco si cerca con il suo identificativo: niente locandine di un gioco sbagliato. Unica eccezione: Steam completa i giochi degli altri launcher, e solo se il titolo nei due negozi è identico, a parte maiuscole e segni.
- La locandina di riserva si usa se la prima manca o è quasi vuota, per esempio un logo su fondo nero. Si riconosce dal peso del file rispetto alla misura **[V]** su sette giochi.
- Le richieste partono solo dal trasmettitore e contengono solo l'identificativo del gioco o il suo titolo. Schede e immagini restano sul PC: si richiedono dopo 30 giorni, oppure il giorno dopo se manca qualcosa. Una risposta incompleta non cancella quello che c'era.
- Le immagini si scaricano solo dai server dei negozi, solo se sono davvero JPEG o PNG e fino a 20 MB. Quelle che non servono più si tolgono, sul PC e sul ricevitore.
- Il gioco in primo piano usa lo sfondo; il titolo è scritto con il carattere di SuperExp, non con il logo del gioco (vedi sezione 22).
- Se Metacritic manca, la riga non compare. Capita anche con giochi molto noti.
- **Epic:** gli indirizzi di locandina e sfondo sono già sul PC, nel catalogo del launcher (`Data\Catalog\catcache.bin`, JSON in Base64) **[V]**. I testi no, perché lì le lettere accentate sono perse: arrivano dalla scheda del negozio, cercata con lo spazio dei nomi del gioco (`store-content-ipv4.ak.epicgames.com`) **[V]**. Metacritic e locandina di riserva da Steam, se il titolo è identico.
- **Tutti gli altri launcher e i giochi aggiunti a mano:** scheda e immagini vengono da Steam, poi dal catalogo Microsoft, solo se il titolo è identico; altrimenti resta il riquadro con il titolo. Per quelli aggiunti a mano il titolo si corregge dalla finestra del trasmettitore.
- IGDB e RAWG chiedono una chiave personale, che non deve mai entrare nel repository: non si usano.
- Da prevedere: correzione a mano di titolo e locandina anche per i giochi dei launcher.

## 22. Aspetto: la luce **[D]**

Il punto acceso del marchio dice se il PC è pronto. La luce dice che cosa stai scegliendo.

| Il punto | Significa |
| --- | --- |
| Vuoto | Il PC non risponde |
| Pulsa | Si cerca il PC |
| Pieno | Il PC è pronto |

- **La voce scelta è piena di luce**, con testo scuro. Le locandine crescono e prendono un bordo chiaro. Si riconosce da lontano e senza distinguere i colori. Accanto alla selezione non c'è nessun altro segno: il punto che la seguiva è stato tolto su richiesta.
- **Una schermata nuova si apre in un cerchio dalla voce scelta**, e così anche l'avvio di un gioco.
- **Ogni gioco colora la stanza.** Fondo, piano e luce si ricavano dalla locandina: la tinta più presente tra gli scuri e la più viva tra i chiari. Luminosità e saturazione sono fissate in OKLCH, così il testo si legge con qualsiasi gioco; i test provano i casi estremi. Con il PC spento la stanza perde i colori.
- **La scheda proietta la copertina del gioco**, alta quanto lo schermo, sul lato destro; Home e libreria usano lo sfondo largo. Se una delle due immagini manca si usa l'altra. Le informazioni stanno a sinistra e non coprono la copertina.
- **I titoli si allargano fino a riempire lo spazio.** Carattere Anybody (licenza OFL, nel repository), con asse di larghezza variabile. Per questo in Home non si usa il logo del gioco: ha forme e margini diversi per ogni titolo, spesso manca, e la schermata cambierebbe equilibrio a ogni gioco. Il titolo sostituisce anche le locandine mancanti.
- **Il menu è un pannello**: la schermata da cui si arriva resta visibile, scurita. Il pannello rapido fa lo stesso da destra.
- **Il ritorno riprende l'avvio**: stesso cerchio con la locandina, nello stesso posto.
- **Un valore che si regola** ha due frecce ai lati: sinistra e destra lo cambiano, A passa al successivo. La freccia spenta dice che si è in fondo.

**Prestazioni.** Lo sfondo sfocato e sfumato si prepara una volta per gioco e resta un'immagine sola; se ne conservano otto. Durante la partita la schermata di avvio resta dietro al gioco: dopo l'apertura è ferma, senza animazioni continue. L'unica animazione senza fine è la ricerca del PC al primo avvio. Se il sistema chiede meno movimento, le schermate cambiano senza animazioni.

**Verificato:** ogni voce si raggiunge dal controller (test automatico su Home, menu, libreria, ricerca, qualità, avanzate, scheda, ritorno e pannello rapido), le schermate a 1920x1080 e 1280x800, l'avvio su Linux. **Da provare [P]:** fluidità in 4K su grafica integrata, lettura dal divano, controller fisico.
