# Motore di Moonlight

Riceve il gioco dal PC: rete, immagine, suono e comandi. È [Moonlight per Android](https://github.com/moonlight-stream/moonlight-android) **12.2**, di Cameron Gutman e degli altri autori di Moonlight, modificato per SuperExp dal 1° gennaio 2027.

**Licenza:** GPL versione 3, in `LICENSE.txt`. Vale per questa cartella e per tutta l'app Android che la contiene. Chi riceve l'APK trova i sorgenti in questo repository, alla stessa versione.

## Che cosa c'è

- `src/main/java/com/limelight`: i sorgenti Java, con i nomi originali.
- La parte in C (`moonlight-common-c`, `moonlight-core`) non si compila qui: `build.gradle.kts` la prende dall'APK che F-Droid costruisce dai [sorgenti](https://f-droid.org/repo/com.limelight_315_src.tar.gz) della stessa versione, e ne controlla l'impronta.

## Che cosa è cambiato

- Tolte le schermate di Moonlight: elenco dei PC e dei giochi, impostazioni, aiuto, scorciatoie. Tolte anche la ricerca dei PC in rete e l'accensione da lontano.
- Nessuna finestra di Android sopra al gioco: un problema finisce in `Game.problem` e lo mostra SuperExp.
- Nessuna richiesta a server esterni: tolta la prova della connessione verso Internet.
- A fine partita `Game.stats` dice quante immagini si sono perse e quanto tempo serve per aprirle.
- La dimensione dei pacchetti si sceglie (`superexp_packet_size`).
- Testi in italiano.
- L'attività `Game` si apre solo da SuperExp.

Le regolazioni restano nelle preferenze dell'app con i nomi di `PreferenceConfiguration`: le riscrive SuperExp a ogni avvio (`Choices.kt`). Abbinamento e avvio sono in `Engine.kt`.

## Passare a una versione nuova

1. Confronta i sorgenti della versione nuova con quelli della 12.2 e riporta qui le differenze.
2. Cambia insieme indirizzi e impronta in `build.gradle.kts`: la parte in C e quella Java devono essere della stessa versione.
3. Prova abbinamento e streaming con il pacchetto **release**: la compressione può togliere classi caricate per nome, e le prove automatiche non se ne accorgono (`regole.pro`).
