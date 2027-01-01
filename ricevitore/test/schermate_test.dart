import 'dart:async';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepads/gamepads.dart';
import 'package:superexp/src/app.dart';
import 'package:superexp/src/archivio.dart';
import 'package:superexp/src/aspetto/luce.dart';
import 'package:superexp/src/aspetto/tema.dart';
import 'package:superexp/src/aspetto/titolo.dart';
import 'package:superexp/src/comandi.dart';
import 'package:superexp/src/modello.dart';
import 'package:superexp/src/pc.dart';
import 'package:superexp/src/stato.dart';
import 'package:superexp/src/streaming.dart';

/// Un PC che risponde subito, senza rete.
class _FakePc extends AppState {
  _FakePc(super.archive) {
    link = Link.connected;
  }

  /// Che cosa resta aperto dopo lo streaming.
  bool leaves = true;
  int plays = 0, sleeps = 0;

  @override
  Future<bool> play(Game game, Screen screen) async {
    plays++;
    launching = game;
    notifyListeners();
    await Future<void>.delayed(const Duration(seconds: 1));
    running = leaves ? game.id : null;
    launching = null;
    notifyListeners();
    return leaves;
  }

  @override
  Future<void> closeGame() async {
    closing = true;
    notifyListeners();
    await Future<void>.delayed(const Duration(seconds: 1));
    closing = false;
    running = null;
    notifyListeners();
  }

  @override
  Future<void> sleepPc() async {
    sleeps++;
    running = null;
    link = Link.offline;
    notifyListeners();
  }

  /// I launcher aperti, con il gioco di cui si vuole la pagina.
  final opened = <(String, String?)>[];
  final removed = <String>[];
  bool removes = true;

  @override
  Future<void> openLauncher(Launcher launcher, Screen screen, {Game? page}) async {
    opened.add((launcher.id, page?.id));
    launching = launcher.game;
    notifyListeners();
    await Future<void>.delayed(const Duration(seconds: 1));
    launching = null;
    notifyListeners();
  }

  @override
  Future<void> install(StoreGame game, Screen screen) => openLauncher(launchers.firstWhere((l) => l.id == game.launcher), screen, page: Game(id: game.id, title: game.title));

  @override
  File? storeCover(StoreGame game) => null;

  @override
  Future<void> uninstall(Game game) async {
    removing = game;
    notifyListeners();
    await Future<void>.delayed(const Duration(seconds: 1));
    removing = null;
    removed.add(game.id);
    removes ? games = [...games.where((g) => g.id != game.id)] : problem = 'Non si è disinstallato.';
    notifyListeners();
  }

  @override
  Future<void> refresh() async {}
}

/// Usa le schermate solo con il controller, come dal divano.
void main() {
  late Directory folder;
  late AppState state;
  late StreamController<NormalizedGamepadEvent> pad;
  late Controller controller;

  // Con i caratteri veri: quelli finti dei test hanno larghezze diverse e nascondono i testi troppo lunghi.
  setUpAll(() async {
    for (final (family, file) in [('Manrope', 'Manrope'), ('Anybody', 'Anybody'), ('JetBrains Mono', 'JetBrainsMono')]) {
      final bytes = File('caratteri/$file.ttf').readAsBytesSync();
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });

  setUp(() {
    folder = Directory.systemTemp.createTempSync('superexp');
    pad = StreamController.broadcast(sync: true);
  });
  tearDown(() {
    controller.dispose();
    folder.deleteSync(recursive: true);
  });

  Future<void> start(WidgetTester tester, {int games = 3, bool paired = true, String title = 'Gioco', AppState Function(Archive)? pc}) async {
    final archive = Archive(folder.path);
    // La ricerca del PC pulsa senza fine: con le animazioni ridotte le prove possono aspettare che tutto si fermi.
    tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(disableAnimations: !paired);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    if (paired) archive.write('pc', const PairedPc(address: '127.0.0.1', port: 1, name: 'PC', fingerprint: '', token: '').toJson());
    archive.write('libreria', {
      'revision': 'r',
      'games': [
        for (var i = 0; i < games; i++)
          Game(
            id: 'steam:$i',
            title: '$title $i',
            lastPlayed: i == 1 ? DateTime.now() : null,
            info: const GameInfo(description: 'Descrizione', developers: ['Studio'], releaseDate: '1 gen 2020', metacritic: 90),
          ).toJson(),
      ],
    });
    state = pc == null ? AppState(archive) : pc(archive);
    controller = Controller(events: pad.stream);
    tester.view.physicalSize = const Size(2560, 1440);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SuperExpApp(state: state));
    await tester.pumpAndSettle();
  }

  void send(GamepadButton? button, double value, {GamepadAxis? axis}) => pad.add(NormalizedGamepadEvent(
      gamepadId: '0', timestamp: 0, button: button, axis: axis, value: value,
      rawEvent: GamepadEvent(gamepadId: '0', timestamp: 0, type: KeyType.button, key: '0', value: value)));

  Future<void> press(WidgetTester tester, GamepadButton button) async {
    send(button, 1);
    await tester.pump(const Duration(milliseconds: 30));
    send(button, 0);
    await tester.pumpAndSettle();
  }

  testWidgets("all'apertura c'è l'ultimo gioco, già pronto da avviare", (tester) async {
    await start(tester);
    expect(find.textContaining('Ultimo gioco'), findsOneWidget);
    expect(state.featured!.title, 'Gioco 1');
    expect(FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<Stack>(), isNotNull);
    await press(tester, GamepadButton.dpadRight);
    await press(tester, GamepadButton.a);
    expect(find.text('90'), findsOneWidget);
    expect(find.text('su 100'), findsOneWidget);
    expect(find.text('Studio'), findsOneWidget);
    await press(tester, GamepadButton.b);
    expect(find.textContaining('Ultimo gioco'), findsOneWidget);
  });

  testWidgets('Y aggiunge a Gioca dopo il gioco selezionato, e lo toglie', (tester) async {
    await start(tester);
    await press(tester, GamepadButton.y);
    expect(state.later.map((g) => g.title), ['Gioco 1']);
    await press(tester, GamepadButton.y);
    expect(state.later, isEmpty);
  });

  testWidgets('si scende nella fila dei giochi e si torna su', (tester) async {
    await start(tester);
    await press(tester, GamepadButton.dpadDown);
    await press(tester, GamepadButton.y);
    expect(state.later.single.title, 'Gioco 0');
    await press(tester, GamepadButton.dpadUp);
    await press(tester, GamepadButton.y);
    expect(state.later.map((g) => g.title), ['Gioco 0', 'Gioco 1']);
  });

  testWidgets('L1 e R1 cambiano scheda', (tester) async {
    await start(tester);
    expect(find.text('Aggiungi\nun gioco'), findsNothing);
    await press(tester, GamepadButton.leftBumper);
    expect(find.text('Aggiungi\nun gioco'), findsOneWidget);
    await press(tester, GamepadButton.dpadDown);
    await press(tester, GamepadButton.a);
    expect(find.text('Scegli i giochi per dopo'), findsOneWidget);
    await press(tester, GamepadButton.dpadRight);
    await press(tester, GamepadButton.a);
    await press(tester, GamepadButton.b);
    expect(state.later.single.title, 'Gioco 1');
  });

  testWidgets('dal menu si sceglie la qualità', (tester) async {
    await start(tester);
    await press(tester, GamepadButton.start);
    await press(tester, GamepadButton.dpadDown);
    await press(tester, GamepadButton.dpadDown);
    await press(tester, GamepadButton.a);
    await press(tester, GamepadButton.dpadRight);
    await press(tester, GamepadButton.a);
    expect(state.quality, Quality.fast);
    expect(AppState(Archive(folder.path)).quality, Quality.fast);
    await press(tester, GamepadButton.b);
    await press(tester, GamepadButton.start);
    expect(find.textContaining('Ultimo gioco'), findsOneWidget);
  });

  testWidgets('la levetta muove una volta e poi ripete se resta premuta', (tester) async {
    await start(tester, games: 10);
    await press(tester, GamepadButton.dpadDown);
    send(null, 1, axis: GamepadAxis.leftStickX);
    await tester.pump(const Duration(milliseconds: 100));
    send(null, .9, axis: GamepadAxis.leftStickX);
    await tester.pump(const Duration(milliseconds: 100));
    send(null, 0, axis: GamepadAxis.leftStickX);
    await tester.pumpAndSettle();
    await press(tester, GamepadButton.y);
    expect(state.later.single.title, 'Gioco 1');
  });

  testWidgets('durante lo streaming il controller non muove la Home', (tester) async {
    await start(tester);
    controller.enabled = false;
    await press(tester, GamepadButton.y);
    expect(state.later, isEmpty);
  });

  testWidgets('un problema si legge e si chiude con il controller, poi la selezione torna', (tester) async {
    await start(tester);
    state.problem = 'Moonlight non è installato.';
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    state.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Moonlight non è installato.'), findsOneWidget);
    await press(tester, GamepadButton.a);
    expect(find.text('Moonlight non è installato.'), findsNothing);
    await press(tester, GamepadButton.y);
    expect(state.later, isNotEmpty);
  });

  testWidgets('senza giochi la Home lo spiega', (tester) async {
    await start(tester, games: 0);
    expect(find.text('Nessun gioco, per ora'), findsOneWidget);
    await press(tester, GamepadButton.dpadDown);
    await press(tester, GamepadButton.start);
    expect(find.text('Menu'), findsWidgets);
  });

  testWidgets('se il PC non si trova si può riprovare dal controller', (tester) async {
    await start(tester, paired: false);
    state.link = Link.notFound;
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    state.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Riprova'), findsOneWidget);
    expect(FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<FocusableActionDetector>(), isNotNull);
  });

  testWidgets('un aggiornamento si vede dalla Home e si installa dal menu', (tester) async {
    await start(tester);
    expect(find.text('Aggiorna SuperExp'), findsNothing);
    state.update = '0.2.0';
    state.clearProblem(); // avvisa le schermate
    await tester.pumpAndSettle();
    expect(find.text('Menu: aggiornamento disponibile'), findsOneWidget);
    await press(tester, GamepadButton.start);
    expect(find.text('Aggiorna SuperExp'), findsOneWidget);
    expect(find.text('Versione 0.2.0'), findsOneWidget);
  });

  /// Prova tutte le frecce da ogni voce raggiunta, finché non se ne trovano altre.
  Future<void> everythingReachable(WidgetTester tester) async {
    const arrows = [GamepadButton.dpadDown, GamepadButton.dpadRight, GamepadButton.dpadUp, GamepadButton.dpadLeft];
    FocusNode focus() => FocusManager.instance.primaryFocus!;
    final reached = {focus()}, queue = [focus()];
    while (queue.isNotEmpty) {
      final from = queue.removeLast();
      for (final arrow in arrows) {
        from.requestFocus();
        await tester.pumpAndSettle();
        await press(tester, arrow);
        if (reached.add(focus())) queue.add(focus());
      }
    }
    final all = {for (final item in find.byType(Selezionabile).evaluate()) if (item.renderObject!.attached && ModalRoute.isCurrentOf(item)!) item};
    final lit = {for (final node in reached) node.context!.findAncestorStateOfType<State<Selezionabile>>()?.context};
    expect(all, isNotEmpty);
    expect(lit, containsAll(all));
  }

  testWidgets('dal controller si raggiunge ogni voce di ogni schermata', (tester) async {
    await start(tester, games: 5);
    await everythingReachable(tester);
    await press(tester, GamepadButton.leftBumper);
    await everythingReachable(tester);
    await press(tester, GamepadButton.start);
    await everythingReachable(tester);
    for (final label in ['Libreria', 'Cerca', 'Qualità dello streaming']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await everythingReachable(tester);
      await press(tester, GamepadButton.b);
    }
    await press(tester, GamepadButton.b);
    await press(tester, GamepadButton.x);
    await everythingReachable(tester);
  });

  testWidgets('la voce scelta si accende, senza altri segni accanto', (tester) async {
    await start(tester);
    void onlyLit() {
      final lit = <RenderBox>[
        for (final box in find.byType(DecoratedBox).evaluate())
          if ((box.widget as DecoratedBox).decoration case BoxDecoration d when d.color == Tema.acceso || (d.border is Border && (d.border! as Border).top.color == Tema.acceso))
            box.renderObject! as RenderBox,
      ];
      expect(lit, hasLength(1));
      final focused = FocusManager.instance.primaryFocus!.context!.findRenderObject()! as RenderBox;
      final centre = focused.localToGlobal(focused.size.center(Offset.zero));
      expect((lit.single.localToGlobal(lit.single.size.center(Offset.zero)) - centre).distance, lessThan(30));
      final screen = tester.renderObject<RenderBox>(find.byType(Navigator));
      expect((screen.localToGlobal(Selezionabile.centro) - centre).distance, lessThan(30), reason: 'le schermate si aprono da qui');
      expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PuntoAcceso), findsNothing);
    }

    onlyLit();
    for (final button in [GamepadButton.dpadRight, GamepadButton.dpadDown, GamepadButton.x]) {
      await press(tester, button);
      onlyLit();
    }
    await press(tester, GamepadButton.b);
    await press(tester, GamepadButton.start);
    onlyLit();
  });

  testWidgets('i titoli molto lunghi restano nello schermo', (tester) async {
    await start(tester, title: 'Il lunghissimo e straordinario viaggio del cavaliere senza nome: edizione definitiva del decennale');
    await press(tester, GamepadButton.x);
    expect(tester.takeException(), isNull);
    for (final title in find.byType(Titolo).evaluate()) {
      final box = title.renderObject! as RenderBox;
      expect(box.localToGlobal(box.size.bottomRight(Offset.zero)).dx, lessThan(2560));
    }
  });

  testWidgets('il numero di abbinamento si legge tutto', (tester) async {
    await start(tester, paired: false);
    state
      ..code = '482913'
      ..link = Link.confirming;
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    state.notifyListeners();
    await tester.pumpAndSettle();
    expect(tester.renderObject<RenderParagraph>(find.descendant(of: find.text('482 913'), matching: find.byType(RichText))).didExceedMaxLines, isFalse);
  });

  bool focused(String label) => find.descendant(of: find.byWidget(FocusManager.instance.primaryFocus!.context!.widget), matching: find.text(label)).evaluate().isNotEmpty;

  /// Avvia l'ultimo gioco e aspetta la fine dello streaming.
  Future<_FakePc> playAndLeave(WidgetTester tester, {String title = 'Gioco', bool leaves = true}) async {
    await start(tester, title: title, pc: _FakePc.new);
    final pc = (state as _FakePc)..leaves = leaves;
    await press(tester, GamepadButton.a);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    return pc;
  }

  group('ritorno dal gioco', () {
    testWidgets('se il gioco è rimasto aperto si sceglie che cosa farne', (tester) async {
      await playAndLeave(tester);
      expect(find.textContaining('è ancora aperto sul PC'), findsOneWidget);
      expect(focused('Riprendi'), isTrue);
      await everythingReachable(tester);
      await press(tester, GamepadButton.b);
      expect(find.text('Aperto sul PC, fermo dove l’hai lasciato'), findsOneWidget);
      expect(focused('Riprendi'), isTrue, reason: 'la selezione torna in Home');
    });

    testWidgets('se il gioco si è chiuso si torna in Home, con la selezione al suo posto', (tester) async {
      await playAndLeave(tester, leaves: false);
      expect(find.textContaining('è ancora aperto sul PC'), findsNothing);
      expect(focused('Gioca'), isTrue);
    });

    testWidgets('Riprendi torna nel gioco senza accumulare schermate', (tester) async {
      final pc = await playAndLeave(tester);
      await press(tester, GamepadButton.a);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(pc.plays, 2);
      expect(focused('Riprendi'), isTrue);
      pc.leaves = false;
      await press(tester, GamepadButton.a);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('è ancora aperto sul PC'), findsNothing);
      expect(focused('Gioca'), isTrue);
    });

    testWidgets('Chiudi il gioco lo dice e poi torna in Home', (tester) async {
      final pc = await playAndLeave(tester);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.dpadDown);
      send(GamepadButton.a, 1);
      await tester.pump(const Duration(milliseconds: 30));
      send(GamepadButton.a, 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('si sta chiudendo…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(pc.running, isNull);
      expect(focused('Gioca'), isTrue);
    });

    testWidgets('Sospendi il PC torna in Home', (tester) async {
      final pc = await playAndLeave(tester);
      for (var i = 0; i < 3; i++) {
        await press(tester, GamepadButton.dpadDown);
      }
      await press(tester, GamepadButton.a);
      expect(pc.sleeps, 1);
      expect(find.text('PC non raggiungibile'), findsOneWidget);
      expect(focused('Gioca'), isTrue);
    });

    testWidgets('un titolo molto lungo ci sta', (tester) async {
      await playAndLeave(tester, title: 'Il lunghissimo e straordinario viaggio del cavaliere senza nome: edizione definitiva');
      expect(tester.takeException(), isNull);
      expect(find.text('Sospendi il PC'), findsOneWidget);
    });
  });

  group('pannello rapido', () {
    testWidgets('si apre e si chiude con lo stesso tasto', (tester) async {
      await start(tester, pc: _FakePc.new);
      await press(tester, GamepadButton.back);
      expect(find.text('Pronto'), findsOneWidget);
      expect(find.text('3 giochi'), findsOneWidget);
      await everythingReachable(tester);
      await press(tester, GamepadButton.back);
      expect(find.text('Pronto'), findsNothing);
      expect(focused('Gioca'), isTrue);
    });

    testWidgets('accende HDR e lo ricorda', (tester) async {
      await start(tester, pc: _FakePc.new);
      await press(tester, GamepadButton.back);
      await press(tester, GamepadButton.dpadRight);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.a);
      expect(find.text('Acceso'), findsOneWidget);
      expect(AppState(Archive(folder.path)).streaming.hdr, isTrue);
    });

    testWidgets('con un gioco aperto la sospensione si conferma', (tester) async {
      final pc = await playAndLeave(tester);
      await press(tester, GamepadButton.b);
      await press(tester, GamepadButton.back);
      expect(find.text('In gioco'), findsOneWidget);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.a);
      expect(pc.sleeps, 0);
      expect(focused('Un gioco è aperto: sospendi lo stesso'), isTrue);
      await press(tester, GamepadButton.a);
      expect(pc.sleeps, 1);
      expect(find.text('Pannello rapido'), findsOneWidget, reason: 'resta solo la voce nella barra in basso');
    });

    testWidgets('il gioco aperto si può chiudere anche più tardi, da qui', (tester) async {
      await playAndLeave(tester);
      await press(tester, GamepadButton.b);
      await press(tester, GamepadButton.back);
      await press(tester, GamepadButton.a);
      expect(find.text('Chiudi il gioco'), findsOneWidget);
    });
  });

  group('ricerca', () {
    Future<void> openSearch(WidgetTester tester, {int games = 12}) async {
      await start(tester, games: games);
      await press(tester, GamepadButton.start);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.a);
    }

    testWidgets('si scrive con il controller e si passa ai risultati', (tester) async {
      await openSearch(tester);
      expect(focused('G'), isTrue);
      await press(tester, GamepadButton.a);
      expect(find.text('12 giochi trovati.'), findsOneWidget);
      await press(tester, GamepadButton.y);
      await press(tester, GamepadButton.a);
      expect(find.text('Nessun gioco con queste lettere.'), findsOneWidget);
      await press(tester, GamepadButton.rightBumper);
      expect(focused('G'), isTrue, reason: 'senza risultati la selezione non si muove');
      await press(tester, GamepadButton.x);
      await press(tester, GamepadButton.x);
      await press(tester, GamepadButton.rightBumper);
      await press(tester, GamepadButton.a);
      expect(find.text('Descrizione'), findsOneWidget);
      await press(tester, GamepadButton.b);
      await press(tester, GamepadButton.leftBumper);
      expect(focused('G'), isTrue);
      await press(tester, GamepadButton.b);
      expect(find.text('Qualità dello streaming'), findsOneWidget);
    });

    testWidgets('tastiera e risultati si raggiungono per intero', (tester) async {
      await openSearch(tester, games: 4); // pochi, così la griglia non scorre e nessuna locandina viene smontata
      await press(tester, GamepadButton.a);
      await everythingReachable(tester);
    });

    testWidgets('una tastiera vera scrive, anche dai risultati', (tester) async {
      await openSearch(tester);
      for (final (key, c) in [(LogicalKeyboardKey.keyG, 'g'), (LogicalKeyboardKey.keyI, 'i'), (LogicalKeyboardKey.keyO, 'o')]) {
        await tester.sendKeyEvent(key, character: c);
      }
      await tester.pumpAndSettle();
      expect(find.text('gio'), findsOneWidget);
      await press(tester, GamepadButton.rightBumper);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyX, character: 'x');
      await tester.pumpAndSettle();
      expect(find.text('giox'), findsOneWidget);
      expect(focused('G'), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(find.text('gio'), findsOneWidget);
    });
  });

  group('qualità avanzata', () {
    Future<void> openAdvanced(WidgetTester tester) async {
      await start(tester);
      await press(tester, GamepadButton.back);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.a);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.a);
      expect(find.text('Qualità avanzata'), findsOneWidget);
    }

    testWidgets('sinistra e destra cambiano il valore, X rimette quelli del profilo', (tester) async {
      await openAdvanced(tester);
      await press(tester, GamepadButton.dpadLeft);
      expect(state.streaming.height, 0);
      await press(tester, GamepadButton.dpadRight);
      await press(tester, GamepadButton.dpadRight);
      expect(state.streaming.height, 1080);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.a);
      expect(state.streaming.fps, 30);
      expect(AppState(Archive(folder.path)).streaming.toJson(), state.streaming.toJson());
      await press(tester, GamepadButton.b);
      expect(find.textContaining('Con le tue modifiche.'), findsOneWidget);
      await press(tester, GamepadButton.a);
      await press(tester, GamepadButton.x);
      expect(state.streaming.toJson(), const StreamSettings().toJson());
    });

    testWidgets('ogni riga si raggiunge e si cambia', (tester) async {
      await openAdvanced(tester);
      await everythingReachable(tester);
      for (var i = 0; i < 7; i++) {
        await press(tester, GamepadButton.dpadUp);
      }
      for (var i = 0; i < 7; i++) {
        await press(tester, GamepadButton.dpadRight);
        await press(tester, GamepadButton.dpadDown);
      }
      expect(state.streaming.toJson(), const StreamSettings(height: 720, fps: 30, mbps: 10, codec: VideoCodec.hevc, hdr: true, audio: AudioLayout.surround51, stats: true).toJson());
    });

    testWidgets('scegliere un profilo toglie le modifiche a mano', (tester) async {
      await openAdvanced(tester);
      await press(tester, GamepadButton.dpadRight);
      await press(tester, GamepadButton.b);
      await press(tester, GamepadButton.dpadUp);
      await press(tester, GamepadButton.a);
      expect(state.streaming.changed, isFalse);
    });
  });

  group('launcher', () {
    const steam = Launcher('launcher:steam', 'Steam', usesPad: true), epic = Launcher('launcher:epic', 'Epic Games');

    Future<_FakePc> openLaunchers(WidgetTester tester, {List<Launcher> launchers = const [epic, steam]}) async {
      await start(tester, pc: (archive) => _FakePc(archive)..launchers = launchers);
      await press(tester, GamepadButton.start);
      for (var i = 0; i < 3; i++) {
        await press(tester, GamepadButton.dpadDown);
      }
      expect(focused('Installa giochi'), isTrue);
      await press(tester, GamepadButton.a);
      return state as _FakePc;
    }

    testWidgets('dal menu si apre un launcher sulla TV, e si sa come tornare', (tester) async {
      final pc = await openLaunchers(tester);
      expect(focused('Epic Games'), isTrue);
      await everythingReachable(tester);
      await press(tester, GamepadButton.dpadUp);
      await press(tester, GamepadButton.dpadDown);
      send(GamepadButton.a, 1);
      await tester.pump(const Duration(milliseconds: 30));
      send(GamepadButton.a, 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Sto aprendo'), findsOneWidget);
      expect(find.textContaining('Menu, View, L1 e R1'), findsNWidgets(2), reason: 'prima di aprire e mentre si apre');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(pc.opened, [('launcher:steam', null)]);
      expect(focused('Steam'), isTrue, reason: 'si torna da dove si era partiti');
    });

    testWidgets('con tanti launcher si arriva fino in fondo', (tester) async {
      final pc = await openLaunchers(tester, launchers: [for (var i = 0; i < 14; i++) Launcher('launcher:$i', 'Launcher $i')]);
      await everythingReachable(tester);
      for (var i = 0; i < 14; i++) {
        await press(tester, GamepadButton.dpadDown);
      }
      await press(tester, GamepadButton.a);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(pc.opened.single.$1, 'launcher:13');
    });

    testWidgets('senza launcher si spiega perché e si torna indietro', (tester) async {
      await openLaunchers(tester, launchers: const []);
      expect(find.textContaining('versione nuova'), findsOneWidget);
      expect(focused('Indietro'), isTrue);
      await press(tester, GamepadButton.a);
      expect(focused('Installa giochi'), isTrue);
    });

    Future<_FakePc> openStore(WidgetTester tester, {int count = 60}) async {
      await start(tester, pc: (archive) => _FakePc(archive)
        ..launchers = const [epic, steam]
        ..store = [for (var i = 0; i < count; i++) StoreGame(id: 'negozio:steam:$i', title: 'Avventura $i', launcher: 'launcher:steam', cover: '$i', game: 'steam:$i', size: 7503421440, description: 'Una frase.')]);
      await press(tester, GamepadButton.start);
      for (var i = 0; i < 3; i++) {
        await press(tester, GamepadButton.dpadDown);
      }
      await press(tester, GamepadButton.a);
      expect(focused('I tuoi giochi Steam'), isTrue);
      await everythingReachable(tester);
      for (var i = 0; i < 3; i++) {
        await press(tester, GamepadButton.dpadUp);
      }
      await press(tester, GamepadButton.a);
      return state as _FakePc;
    }

    testWidgets('dal catalogo si arriva alla pagina del launcher che installa', (tester) async {
      final pc = await openStore(tester);
      expect(find.textContaining('già sul PC'), findsOneWidget, reason: 'il primo è nella libreria');
      for (var i = 0; i < 3; i++) {
        await press(tester, GamepadButton.dpadRight);
      }
      await press(tester, GamepadButton.a);
      expect(find.text('Una frase.'), findsOneWidget);
      expect(find.textContaining('7,5 GB'), findsOneWidget);
      expect(focused('Installa'), isTrue);
      await everythingReachable(tester);
      await press(tester, GamepadButton.a);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(pc.opened, [('launcher:steam', 'negozio:steam:3')]);
      expect(find.text('Una frase.'), findsOneWidget, reason: 'si torna da dove si era partiti');
    });

    testWidgets('un gioco del catalogo già sul PC porta alla sua scheda', (tester) async {
      final pc = await openStore(tester);
      await press(tester, GamepadButton.a);
      expect(focused('Apri la scheda'), isTrue);
      await press(tester, GamepadButton.a);
      expect(find.text('Descrizione'), findsOneWidget);
      expect(pc.opened, isEmpty);
    });

    testWidgets('nel catalogo si scende fino in fondo e si cerca per nome', (tester) async {
      await openStore(tester);
      for (var i = 0; i < 12; i++) {
        await press(tester, GamepadButton.dpadDown);
      }
      expect(find.text('59'), findsOneWidget, reason: 'senza locandina il titolo sta su più righe');
      await press(tester, GamepadButton.y);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit4, character: '4');
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2, character: '2');
      await tester.pumpAndSettle();
      expect(find.text('1 gioco trovato.'), findsOneWidget);
      await press(tester, GamepadButton.rightBumper);
      await press(tester, GamepadButton.a);
      expect(focused('Installa'), isTrue);
    });

    Future<_FakePc> openSheet(WidgetTester tester, {String? launcher = 'launcher:steam', bool removable = false}) async {
      await start(tester, pc: (archive) {
        final pc = _FakePc(archive)..launchers = const [epic, steam];
        return pc..games = [for (final g in pc.games) Game(id: g.id, title: g.title, lastPlayed: g.lastPlayed, info: g.info, launcher: launcher, removable: removable)];
      });
      await press(tester, GamepadButton.dpadRight);
      await press(tester, GamepadButton.a);
      expect(find.text('Descrizione'), findsOneWidget);
      await press(tester, GamepadButton.x);
      return state as _FakePc;
    }

    testWidgets('dalla scheda si disinstalla, solo dopo averlo confermato', (tester) async {
      final pc = await openSheet(tester, removable: true);
      expect(focused('Annulla'), isTrue, reason: 'premere A due volte non deve togliere nulla');
      await press(tester, GamepadButton.a);
      await tester.pump(const Duration(seconds: 1));
      expect(pc.removed, isEmpty);
      await press(tester, GamepadButton.x);
      await everythingReachable(tester);
      await press(tester, GamepadButton.b);
      await press(tester, GamepadButton.x);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.a);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(pc.removed, ['steam:1']);
      expect(find.text('Non è più sul PC'), findsOneWidget);
      await press(tester, GamepadButton.a);
      expect(focused('Scheda'), isTrue, reason: 'si torna da dove si era partiti');
    });

    testWidgets('se la disinstallazione non riesce lo si legge', (tester) async {
      final pc = await openSheet(tester, removable: true);
      pc.removes = false;
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.a);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Non si è disinstallato.'), findsOneWidget);
      await press(tester, GamepadButton.a);
      expect(focused('Annulla') || focused('Disinstalla'), isTrue);
    });

    testWidgets('gli altri giochi si disinstallano dal loro launcher', (tester) async {
      final pc = await openSheet(tester);
      await press(tester, GamepadButton.dpadDown);
      expect(focused('Apri Steam'), isTrue);
      await press(tester, GamepadButton.a);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(pc.opened, [('launcher:steam', 'steam:1')]);
      expect(pc.removed, isEmpty);
    });

    testWidgets('un gioco aggiunto a mano non si disinstalla da qui', (tester) async {
      await openSheet(tester, launcher: null);
      expect(find.text('Descrizione'), findsOneWidget);
      expect(find.text('Disinstalla'), findsNothing);
    });
  });
}
