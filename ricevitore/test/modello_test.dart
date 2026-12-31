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
    List<String> run(Quality q, Screen s) => moonlightArguments('10.0.0.2', q, s);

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
  });
}
