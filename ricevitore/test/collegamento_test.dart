@Tags(['pc'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/archivio.dart';
import 'package:superexp/src/pc.dart';
import 'package:superexp/src/stato.dart';
import 'package:superexp/src/streaming.dart';

/// Prova vera contro il PC finto: dotnet run --project ../trasmettitore/SuperExp.Simulatore -- --conferma
void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('superexp'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('trova il PC, si abbina, scarica libreria e immagini e le ricorda', () async {
    final state = AppState(Archive(folder.path));
    await state.search();
    expect(state.paired, isTrue, reason: state.problem);
    for (var i = 0; i < 50 && (state.games.isEmpty || state.imagesReady < state.imagesTotal); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(state.link, Link.connected);
    expect(state.games.length, 8);
    expect(state.imagesReady, 8);
    expect(state.featured!.title, 'Orbita Nord');

    final again = AppState(Archive(folder.path));
    expect(again.games.length, 8);
    expect(again.paired, isTrue);
    if (!Platform.isWindows) expect(File('${folder.path}/pc.json').statSync().mode & 0x3f, 0);
  });

  test('avvia un gioco, lo ritrova aperto, lo chiude e sospende il PC', () async {
    if (Platform.environment['MOONLIGHT_FINTO'] == null) return markTestSkipped('serve il Moonlight finto di test/finto nel PATH, e in MOONLIGHT_FINTO una cartella vuota');
    final state = AppState(Archive(folder.path));
    await state.search();
    expect(state.paired, isTrue, reason: state.problem);
    await state.refresh();
    final game = state.games.first;
    expect(await state.play(game, const Screen(1920, 1080, 60)), isTrue, reason: state.problem);
    expect(File('${Platform.environment['MOONLIGHT_FINTO']}/abbinato').existsSync(), isTrue);
    expect(state.running, game.id);
    expect(state.tuningProblem, isNull, reason: 'il PC ha applicato le regolazioni prima di avviare il gioco');
    await state.closeGame();
    expect(state.problem, isNull);
    expect(state.running, isNull);
    await state.sleepPc();
    expect(state.problem, isNull);
    expect(state.link, Link.offline);
  });

  test('misura la rete e si ricorda com’è', () async {
    final state = AppState(Archive(folder.path));
    await state.search();
    await state.refresh(); // la prima volta la prova parte da sola
    for (var i = 0; i < 300 && !state.network.measured && state.measureProblem == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(state.measureProblem, isNull);
    printOnFailure('${state.network.toJson()}');
    expect(state.network.mbps, greaterThanOrEqualTo(60));
    expect(AppState(Archive(folder.path)).network.toJson(), state.network.toJson());
    await state.askTuning();
    expect(state.tuningProblem, isNull);
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('apre un launcher, aspetta che il PC lo lasci e disinstalla un gioco', () async {
    if (Platform.environment['MOONLIGHT_FINTO'] == null) return markTestSkipped('serve un comando moonlight finto, nel PATH, che duri più di 5 secondi');
    final state = AppState(Archive(folder.path));
    await state.search();
    await state.refresh();
    expect(state.launchers.map((l) => l.name), ['Epic Games', 'Steam', 'Xbox e Game Pass']);
    final game = state.games.firstWhere((g) => g.removable);
    await state.openLauncher(state.launchers.first, const Screen(1920, 1080, 60), page: game);
    expect(state.problem, isNull);
    expect(state.running, isNull);
    expect(state.playTime.days, isEmpty);
    await state.uninstall(game);
    expect(state.problem, isNull);
    expect(state.games.any((g) => g.id == game.id), isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('sfoglia il catalogo, prende le locandine solo se servono e installa dal launcher', () async {
    if (Platform.environment['MOONLIGHT_FINTO'] == null) return markTestSkipped('serve un comando moonlight finto, nel PATH, che duri più di 5 secondi');
    final state = AppState(Archive(folder.path));
    await state.search();
    await state.refresh();
    expect((state.storeOf('launcher:xbox').length, state.storeOf('launcher:steam').length), (47, 20));
    final game = state.store.firstWhere((g) => g.id == 'negozio:xbox:1'), none = state.store.firstWhere((g) => g.id == 'negozio:xbox:101');
    expect(Directory('${folder.path}/catalogo').listSync(), isEmpty);
    expect((state.storeCover(game), state.storeCover(none)), (null, null));
    for (var i = 0; i < 50 && state.storeCover(game) == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(state.storeCover(game)?.lengthSync(), greaterThan(1000));
    expect(state.storeCover(none), isNull);
    expect(state.store.firstWhere((g) => g.id == 'negozio:xbox:0').on(state.games)?.title, 'Orbita Nord');
    await state.install(game, const Screen(1920, 1080, 60));
    expect(state.problem, isNull);
    expect(state.running, isNull);
  });

  test('rifiuta un PC con un certificato diverso', () async {
    final found = (await findPcs()).single;
    final client = PcClient(found.address, found.port, fingerprint: '0' * 64, token: 'x');
    await expectLater(client.sync(null), throwsA(isA<HandshakeException>()));
    client.close();
  });
}
