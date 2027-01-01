import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/abbinamento.dart';
import 'package:superexp/src/modello.dart';
import 'package:superexp/src/streaming.dart';

Game game(String id, [DateTime? played]) => Game(id: id, title: id, lastPlayed: played);

void main() {
  test('in primo piano va il gioco usato più di recente', () {
    final games = [game('a', DateTime(2026, 1, 1)), game('b', DateTime(2026, 2, 1)), game('c')];
    expect(lastPlayed(games)!.id, 'b');
  });

  test('se nessun gioco è mai stato aperto si mostra il primo', () {
    expect(lastPlayed([game('a'), game('b')])!.id, 'a');
    expect(lastPlayed([]), isNull);
  });

  test('di un gioco si ricorda da quale launcher viene', () {
    final again = Game.fromJson(const Game(id: 'xbox:a', title: 'a', launcher: 'launcher:xbox', removable: true).toJson());
    expect((again.launcher, again.removable), ('launcher:xbox', true));
    final old = Game.fromJson(const {'id': 'a', 'title': 'a'}); // da un PC con la versione di prima
    expect((old.launcher, old.removable), (null, false));
  });

  group('catalogo', () {
    StoreGame store(String title, {String? game, int? size}) =>
        StoreGame.fromJson({'id': 'negozio:xbox:1', 'title': title, 'launcher': 'launcher:xbox', 'game': game, 'cover': 'c', 'size': size, 'description': null});

    test('si riconosce un gioco già sul PC, anche se viene da un altro negozio', () {
      final games = [const Game(id: 'xbox:forza', title: 'Forza'), const Game(id: 'ea:1', title: 'Battlefield 6')];
      expect(store('Forza Edizione standard', game: 'xbox:forza').on(games)?.id, 'xbox:forza');
      expect(store('Battlefield™ 6', game: 'xbox:bf').on(games)?.id, 'ea:1');
      expect(store('Battlefield', game: 'xbox:altro').on(games), isNull);
      expect(store('™').on([const Game(id: 'a', title: '®')]), isNull, reason: 'senza lettere non si confronta');
    });

    test('la misura si legge a colpo d’occhio', () {
      expect(store('a', size: 103534780416).sizeLabel, '104 GB');
      expect(store('a', size: 7503421440).sizeLabel, '7,5 GB');
      expect(store('a', size: 668512256).sizeLabel, '669 MB');
      expect(store('a').sizeLabel, isNull);
    });
  });

  group('Gioca dopo', () {
    test("mantiene l'ordine di scelta", () {
      final shelf = const Shelf().toggleLater('b').toggleLater('a');
      expect(shelf.laterFrom([game('a'), game('b'), game('c')]).map((g) => g.id), ['b', 'a']);
    });

    test('lo stesso comando toglie il gioco', () {
      expect(const Shelf().toggleLater('a').toggleLater('a').later, isEmpty);
    });

    test('un gioco disinstallato non si vede ma torna se lo si reinstalla', () {
      final shelf = const Shelf().toggleLater('a').toggleLater('b');
      expect(shelf.laterFrom([game('b')]).map((g) => g.id), ['b']);
      expect(shelf.laterFrom([game('a'), game('b')]).map((g) => g.id), ['a', 'b']);
    });

    test('sopravvive al salvataggio', () {
      final again = Shelf.fromJson(const Shelf().toggleLater('b').toggleFavorite('c').toJson());
      expect(again.later, ['b']);
      expect(again.favorites, {'c'});
    });
  });

  test('legge la libreria inviata dal PC, anche con dati mancanti', () {
    final g = Game.fromJson({
      'id': 'steam:1', 'title': 'Uno', 'lastPlayedAt': '2026-12-30T20:00:00+00:00', 'cover': 'abc', 'hero': null, 'logo': null,
      'info': {'description': null, 'developers': ['Studio'], 'publishers': <String>[], 'genres': ['Azione'], 'releaseDate': '1 gen 2020', 'metacritic': null},
    });
    expect(g.info!.developers, ['Studio']);
    expect(g.info!.metacritic, isNull);
    expect(g.lastPlayed!.isUtc, isFalse);
    expect(Game.fromJson({'id': 'x', 'title': 'X'}).info, isNull);
    expect(Game.fromJson(g.toJson()).toJson(), g.toJson());
  });

  test('dice quando si è giocato', () {
    final now = DateTime(2026, 12, 31, 18);
    expect(whenPlayed(DateTime(2026, 12, 31, 1), now), 'Oggi');
    expect(whenPlayed(DateTime(2026, 12, 30, 23, 59), now), 'Ieri');
    expect(whenPlayed(DateTime(2026, 12, 27), now), '4 giorni fa');
    expect(whenPlayed(DateTime(2026, 10, 25), now), '25 ott');
    expect(whenPlayed(DateTime(2025, 10, 25), now), '25 ott 2025');
    expect(whenPlayed(null, now), 'Mai giocato');
  });

  test('il codice di abbinamento è lo stesso calcolato dal PC', () {
    Uint8List fill(int v) => Uint8List(32)..fillRange(0, 32, v);
    expect(pairingCode(fill(1), fill(2), fill(3)), '303274');
  });

  group('Moonlight', () {
    List<String> run(Quality q, Screen s) => moonlightArguments('10.0.0.2', StreamSettings(quality: q), s);

    test('chiede la sola voce SuperExp e non chiude il gioco quando si esce', () {
      final a = run(Quality.auto, const Screen(2560, 1440, 120));
      expect(a.take(3), ['stream', '10.0.0.2', 'SuperExp']);
      expect(a, contains('--no-quit-after'));
    });

    test('Automatica segue lo schermo', () {
      expect(run(Quality.auto, const Screen(2560, 1440, 120)), containsAllInOrder(['2560x1440', '--fps', '120', '--bitrate', '56569']));
      expect(run(Quality.auto, const Screen(3840, 2160, 60)), containsAllInOrder(['3840x2160', '--fps', '60', '--bitrate', '80000']));
    });

    test('Automatica corregge frequenze strane', () {
      expect(run(Quality.auto, const Screen(1920, 1080, 59.94)), containsAllInOrder(['--fps', '60']));
      expect(run(Quality.auto, const Screen(1920, 1080, 0)), containsAllInOrder(['--fps', '60']));
      expect(run(Quality.auto, const Screen(2560, 1440, 165)), containsAllInOrder(['--fps', '120']));
    });

    test('i profili restano dentro i limiti dello schermo', () {
      expect(run(Quality.fast, const Screen(3840, 2160, 120)), containsAllInOrder(['1920x1080', '--fps', '120', '--bitrate', '28284']));
      expect(run(Quality.best, const Screen(1920, 1080, 60)), containsAllInOrder(['1920x1080', '--fps', '60', '--bitrate', '20000']));
    });

    test('le modifiche a mano valgono più del profilo, ma non oltre lo schermo', () {
      const settings = StreamSettings(quality: Quality.fast, height: 2160, fps: 30, mbps: 60, codec: VideoCodec.av1, audio: AudioLayout.surround51, hdr: true, stats: true);
      expect(moonlightArguments('10.0.0.2', settings, const Screen(2560, 1440, 120)),
          containsAllInOrder(['2560x1440', '--fps', '30', '--bitrate', '60000', '--video-codec', 'AV1', '--audio-config', '5.1-surround', '--hdr', '--performance-overlay']));
      expect(run(Quality.auto, const Screen(1920, 1080, 60)), containsAllInOrder(['--video-codec', 'auto', '--audio-config', 'stereo', '--no-hdr', '--no-performance-overlay']));
      expect(StreamSettings.fromJson(settings.toJson()).toJson(), settings.toJson());
    });

    test('ogni regolazione arriva a Moonlight, anche quelle lasciate com’erano', () {
      expect(moonlightArguments('10.0.0.2', const StreamSettings(), const Screen(1920, 1080, 60)),
          containsAll(['--no-yuv444', '--vsync', '--no-frame-pacing', '--no-audio-on-host', '--no-swap-gamepad-buttons', 'auto']));
      expect(moonlightArguments('10.0.0.2', const StreamSettings(), const Screen(1920, 1080, 60)), isNot(contains('--packet-size')));
      const all = StreamSettings(fullColor: true, pacing: true, audioOnPc: true, swapButtons: true, smallPackets: true, decoder: VideoDecoder.software);
      expect(moonlightArguments('10.0.0.2', all, const Screen(1920, 1080, 60)),
          containsAll(['--yuv444', '--vsync', '--frame-pacing', '--audio-on-host', '--swap-gamepad-buttons', '--packet-size', '1024', '--video-decoder', 'software']));
      expect(moonlightArguments('10.0.0.2', all.copyWith(vsync: false), const Screen(1920, 1080, 60)), containsAll(['--no-vsync', '--no-frame-pacing']));
    });

    test('un file di impostazioni vecchio o rovinato non blocca nulla', () {
      expect(StreamSettings.fromJson({'quality': 'fast'}).quality, Quality.fast);
      expect(StreamSettings.fromJson({'quality': 3, 'height': 1, 'fps': 'x', 'codec': null, 'hdr': 'si'}).toJson(), const StreamSettings().toJson());
    });
  });

  group('ricerca', () {
    List<String> find(String text) => [
          for (final g in searchGames([for (final t in ['Sangue di Drago', 'Incanto di Rovi', 'Andromeda', 'L’ultima città', 'Re di Cenere™', 'Portal 2']) Game(id: t, title: t)], text)) g.title,
        ];

    test('prima i titoli che cominciano così, poi le parole, poi il resto', () {
      expect(find('an'), ['Andromeda', 'Sangue di Drago', 'Incanto di Rovi']);
      expect(find('di'), ['Sangue di Drago', 'Incanto di Rovi', 'Re di Cenere™']);
      expect(find('d'), ['Sangue di Drago', 'Incanto di Rovi', 'Re di Cenere™', 'Andromeda']);
    });

    test('accenti, maiuscole e apostrofi non contano', () {
      expect(find('CITTA'), ['L’ultima città']);
      expect(find("l'ultima"), ['L’ultima città']);
      expect(find('portal 2'), ['Portal 2']);
    });

    test('senza lettere non trova nulla, e i segni non sono comandi', () {
      expect(find(' '), isEmpty);
      expect(find('.'), isEmpty);
      expect(find('zz'), isEmpty);
    });
  });

  test('il tempo giocato conta la settimana da lunedì a domenica', () {
    final friday = DateTime(2027, 1, 1, 21);
    var time = const PlayTime().add(DateTime(2026, 12, 27, 21), const Duration(hours: 3)); // domenica prima
    time = time.add(DateTime(2026, 12, 28, 21), const Duration(minutes: 90)).add(friday, const Duration(minutes: 20)).add(friday, const Duration(minutes: 25));
    expect(time.week(friday), [90, 0, 0, 0, 45, 0, 0]);
    expect(time.days.length, 2);
    expect(PlayTime.fromJson(time.toJson()).week(friday), time.week(friday));
    expect([playedFor(45), playedFor(120), playedFor(380)], ['45 min', '2 h', '6 h 20']);
  });
}
