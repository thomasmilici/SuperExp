import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepads/gamepads.dart';
import 'package:superexp/src/android.dart';
import 'package:superexp/src/app.dart';
import 'package:superexp/src/archivio.dart';
import 'package:superexp/src/aspetto/componenti.dart';
import 'package:superexp/src/aspetto/scelte.dart';
import 'package:superexp/src/aspetto/tema.dart';
import 'package:superexp/src/comandi.dart';
import 'package:superexp/src/modello.dart';
import 'package:superexp/src/moonlight.dart';
import 'package:superexp/src/pc.dart';
import 'package:superexp/src/rete.dart';
import 'package:superexp/src/schermate/avanzate.dart';
import 'package:superexp/src/schermate/avvio.dart' show GameCircle;
import 'package:superexp/src/schermate/comuni.dart' show route, screen;
import 'package:superexp/src/schermate/menu.dart';
import 'package:superexp/src/stato.dart';
import 'package:superexp/src/streaming.dart';

/// Un PC che risponde subito, senza rete.
class _FakePc extends AppState {
  _FakePc(super.archive, {super.moonlight}) {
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

  /// Che cosa risponde il PC quando gli si chiede se può cambiare Apollo.
  String? notReady;

  @override
  Future<void> askTuning() async {
    tuningProblem = notReady;
    notifyListeners();
  }

  /// Com'è la rete, oppure null se la prova non riesce.
  Network? found = const Network().measuredAs(mbps: 100, loss: .2, delay: 3.4, jitter: 2, at: DateTime(2027));
  bool stopped = false;

  @override
  Future<void> measure() async {
    measuring = (.5, 60);
    measureProblem = null;
    notifyListeners();
    await Future<void>.delayed(const Duration(seconds: 1));
    measuring = null;
    found == null ? measureProblem = 'Il PC non risponde.' : network = found!;
    notifyListeners();
  }

  @override
  void stopMeasuring() => stopped = true;
}

/// Un dispositivo senza Moonlight, finché qualcuno non lo installa.
class _NoMoonlight extends MoonlightDesktop {
  int installs = 0;
  bool _there = false;
  Completer<MoonlightInstall>? _running;

  @override
  Future<MoonlightInstall> install() {
    installs++;
    return (_running = Completer()).future;
  }

  Future<void> finish(WidgetTester tester, MoonlightInstall result) async {
    _there = result == MoonlightInstall.done;
    _running!.complete(result);
    await tester.pumpAndSettle();
  }

  @override
  Future<void> check(PairedPc pc) async {
    if (!_there) throw const StreamProblem('Serve Moonlight.', setup: true);
  }
}

/// Usa le schermate solo con il controller, come dal divano.
void main() {
  late Directory folder;
  late AppState state;
  late StreamController<NormalizedGamepadEvent> pad;
  late Controller controller;

  /// Giochi che si è provato ad avviare.
  final started = <String>[];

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

  Future<void> start(WidgetTester tester, {int games = 3, bool paired = true, String title = 'Gioco', AppState Function(Archive)? pc, Moonlight? moonlight, Size screen = const Size(2560, 1440), double density = 1}) async {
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
    started.clear();
    state = pc == null ? AppState(archive, moonlight: moonlight ?? _StreamRefused()) : pc(archive);
    state.addListener(() => state.launching != null && state.launching!.id != started.lastOrNull ? started.add(state.launching!.id) : null);
    controller = Controller(events: pad.stream);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = density;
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

  testWidgets('un tasto tenuto premuto vale una volta, anche se il sistema lo ripete', (tester) async {
    await start(tester);
    for (var i = 0; i < 4; i++) {
      send(GamepadButton.y, 1); // Android ripete l'evento finché il tasto è giù
      await tester.pump(const Duration(milliseconds: 50));
    }
    send(GamepadButton.y, 0);
    await tester.pumpAndSettle();
    expect(state.later, hasLength(1));
    await press(tester, GamepadButton.y);
    expect(state.later, isEmpty);
  });

  const phone = Size(2340, 1080), phoneDensity = 2.625;

  testWidgets('su un telefono le scritte sono più grandi che su una TV', (tester) async {
    double textHeight() {
      final box = tester.renderObject<RenderBox>(find.text('Scheda').last);
      return box.localToGlobal(Offset(0, box.size.height)).dy - box.localToGlobal(Offset.zero).dy;
    }

    await start(tester, screen: const Size(1920, 1080));
    final onTv = textHeight() / 1080;
    controller.dispose();
    await start(tester, screen: phone, density: phoneDensity);
    expect(textHeight() / (phone.height / phoneDensity), greaterThan(onTv * 1.1));
  });

  for (final title in ['Gioco', 'Il lunghissimo e straordinario viaggio del cavaliere senza nome: edizione definitiva']) {
    testWidgets('su un telefono ogni schermata ci sta tutta, con titoli di ${title.length} lettere', (tester) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('superexp/android'), (_) async => null);
      await start(tester, games: 8, title: title, pc: (a) => _FakePc(a, moonlight: MoonlightAndroid()), screen: phone, density: phoneDensity);
      final bar = tester.getBottomLeft(find.byType(BarraAlta).first).dy;
      void below() => expect(tester.getTopLeft(find.byType(Titolo).last).dy, greaterThanOrEqualTo(bar));
      below();
      await press(tester, GamepadButton.x);
      below();
      await press(tester, GamepadButton.b);
      for (final label in ['Libreria', 'Cerca', 'Qualità dello streaming']) {
        await press(tester, GamepadButton.start);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        await press(tester, GamepadButton.b);
        await press(tester, GamepadButton.b);
      }
      await press(tester, GamepadButton.back);
      expect(find.text('Pannello rapido'), findsWidgets);
      await press(tester, GamepadButton.b);
      await press(tester, GamepadButton.a);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Sospendi il PC'), findsOneWidget);
      below();
    });
  }

  testWidgets('con il dito i comandi in basso si toccano', (tester) async {
    await start(tester);
    await tester.tap(find.text('Gioca dopo').last);
    await tester.pumpAndSettle();
    expect(state.later.single.title, 'Gioco 1');
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Libreria'), findsOneWidget);
    await tester.tap(find.text('Indietro'));
    await tester.pumpAndSettle();
    expect(find.text('Libreria'), findsNothing);
  });

  // Un dito chiede almeno 48 dp. Le misure sono in punti, come le vede Android.
  const tablets = {'11 pollici': Size(1280, 800), '4:3': Size(1024, 768), '8 pollici': Size(960, 600), 'in verticale': Size(800, 1280), '4:3 in verticale': Size(768, 1024), '8 pollici in verticale': Size(600, 960)};
  for (final MapEntry(key: name, value: size) in tablets.entries) {
    for (final title in ['Gioco', 'Il lunghissimo e straordinario viaggio del cavaliere senza nome: edizione definitiva']) {
      testWidgets('il tasto Aggiorna sta intero anche su telefoni e tablet', (tester) async {
    for (final size in [const Size(2340, 1080) / phoneDensity, ...tablets.values]) {
      await start(tester, screen: size * 2, density: 2);
      state.update = '0.1.0-prova.10';
      state.clearProblem(); // avvisa le schermate
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: '$size');
      final button = tester.getRect(find.widgetWithText(Pulsante, 'Aggiorna SuperExp'));
      expect(Rect.fromLTRB(0, 0, tester.getSize(find.byType(SuperExpApp)).width, double.infinity).contains(button.topRight), isTrue, reason: '$size $button');
    }
  });

  testWidgets('su un tablet $name tutto ci sta e si tocca bene, con titoli di ${title.length} lettere', (tester) async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('superexp/android'), (_) async => null);
        void touchable() {
          for (final item in find.byWidgetPredicate((w) => w is Selezionabile || w is GestureDetector && w.onTap != null).evaluate()) {
            final box = item.renderObject! as RenderBox;
            if (!box.attached || !(ModalRoute.isCurrentOf(item) ?? true)) continue;
            final shown = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
            // Le lettere sono dieci per riga, come in ogni tastiera: conta l'altezza.
            final letter = item.findAncestorWidgetOfExactType<Lettera>() != null;
            expect(letter ? shown.height : shown.shortestSide, greaterThanOrEqualTo(47.9), reason: '${item.widget} $shown');
          }
        }

        await start(tester, title: title, pc: (a) => _FakePc(a, moonlight: MoonlightAndroid()), screen: size * 2, density: 2);
        final bar = tester.getBottomLeft(find.byType(BarraAlta).first).dy;
        void below() => expect(tester.getTopLeft(find.byType(Titolo).last).dy, greaterThanOrEqualTo(bar));
        below();
        touchable();
        await everythingReachable(tester);
        await press(tester, GamepadButton.x);
        below();
        touchable();
        await everythingReachable(tester);
        await press(tester, GamepadButton.b);
        for (final label in ['Libreria', 'Cerca', 'Qualità dello streaming']) {
          await press(tester, GamepadButton.start);
          touchable();
          await tester.tap(find.text(label));
          await tester.pumpAndSettle();
          touchable();
          await everythingReachable(tester);
          await press(tester, GamepadButton.b);
          await press(tester, GamepadButton.b);
        }
        await press(tester, GamepadButton.back);
        touchable();
        await press(tester, GamepadButton.b);
        await press(tester, GamepadButton.a);
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        expect(find.text('Sospendi il PC'), findsOneWidget);
        below();
        touchable();
      });
    }
  }

  testWidgets('su un tablet in verticale ci sta anche la ricerca del PC', (tester) async {
    await start(tester, paired: false, screen: const Size(1600, 2560), density: 2);
    expect(find.text('Cerco il PC'), findsOneWidget);
  });

  testWidgets('dove c’è più spazio le locandine sono più grandi', (tester) async {
    double cover() => tester.getSize(find.byType(Locandina).first).width;
    await start(tester, screen: const Size(1920, 1080));
    final onTv = cover();
    controller.dispose();
    await start(tester, screen: const Size(2048, 1536), density: 2);
    expect(cover(), greaterThan(onTv));
  });

  // Alcuni dispositivi non dicono con che cosa si tocca.
  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.unknown]) {
    testWidgets('con il dito il primo tocco sceglie il gioco, il secondo lo avvia (${kind.name})', (tester) async {
      await start(tester);
      final cover = find.byWidgetPredicate((w) => w is Locandina && w.title == 'Gioco 2');
      await tester.tap(cover, kind: kind);
      await tester.pumpAndSettle();
      expect(started, isEmpty);
      await press(tester, GamepadButton.y);
      expect(state.later.single.title, 'Gioco 2');
      await tester.tap(cover);
      await tester.pumpAndSettle();
      expect(started, ['steam:2']);
    });
  }

  testWidgets('su Android ci sono le stesse regolazioni, tranne quelle che il suo motore non ha', (tester) async {
    await start(tester, moonlight: MoonlightAndroid());
    await press(tester, GamepadButton.start);
    await tester.tap(find.text('Qualità dello streaming'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avanzate'));
    await tester.pumpAndSettle();
    expect(find.text('Risoluzione'), findsOneWidget);
    expect(find.textContaining('4:4:4'), findsNothing);
    await tester.tap(find.text('Fluidità'));
    await tester.pumpAndSettle();
    expect(find.text('Ritmo regolare'), findsOneWidget);
    expect(find.text('Decodifica'), findsNothing);
    expect(find.text('Immagine senza strappi'), findsNothing);
  });

  testWidgets('con il tablet in verticale si gioca lo stesso in orizzontale', (tester) async {
    tester.view.display.size = const Size(1600, 2560);
    addTearDown(tester.view.display.reset);
    final Screen(:width, :height) = screen();
    expect((width, height), (2560, 1600));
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

  testWidgets('Moonlight si installa dal controller, e se non riesce si può riprovare', (tester) async {
    final moonlight = _NoMoonlight();
    await start(tester, pc: (a) => AppState(a, moonlight: moonlight));
    await press(tester, GamepadButton.a);
    expect(find.text('Manca Moonlight'), findsOneWidget);
    await press(tester, GamepadButton.b);
    expect(find.text('Manca Moonlight'), findsNothing);
    expect(moonlight.installs, 0);

    await press(tester, GamepadButton.a);
    await press(tester, GamepadButton.a);
    expect(find.text('Installo Moonlight'), findsOneWidget);
    await press(tester, GamepadButton.b); // a metà non si esce
    expect(find.text('Installo Moonlight'), findsOneWidget);
    await moonlight.finish(tester, MoonlightInstall.failed);
    expect(find.textContaining('Controlla la connessione'), findsOneWidget);

    await press(tester, GamepadButton.a);
    await moonlight.finish(tester, MoonlightInstall.done);
    expect(moonlight.installs, 2);
    expect(find.textContaining('Moonlight'), findsNothing);
    await press(tester, GamepadButton.y); // la selezione è tornata sulla Home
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

  for (final size in const [Size(1280, 720), Size(1040, 480), Size(800, 1280), Size(600, 960)]) {
    testWidgets('chi non trova il PC può comunque aggiornare SuperExp, su ${size.width.round()} x ${size.height.round()}', (tester) async {
      await start(tester, paired: false, screen: size * 2, density: 2);
      state
        ..link = Link.notFound
        ..update = '0.2.0'
        ..clearProblem(); // avvisa le schermate
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final label in const ['Riprova', 'Scrivi l’indirizzo', 'Aggiorna SuperExp', 'Esci']) {
        expect(tester.getRect(find.widgetWithText(Pulsante, label)).right, lessThanOrEqualTo(size.width), reason: label);
      }
      await everythingReachable(tester);
    });

    testWidgets('se il PC non si trova si legge perché, e si scrive l’indirizzo dal controller, su ${size.width.round()} x ${size.height.round()}', (tester) async {
      await start(tester, paired: false, screen: size * 2, density: 2);
      state
        ..link = Link.notFound
        ..report = (SearchReport()
          ..own = ['192.168.4.20']
          ..asked = 761
          ..failed('porta del servizio', const SocketException('', osError: OSError('', 111))))
        ..clearProblem(); // avvisa le schermate
      await tester.pumpAndSettle();
      expect(find.textContaining('questo dispositivo 192.168.4.20, 761 indirizzi provati, porta del servizio: rifiutato'), findsOneWidget);
      expect(tester.takeException(), isNull);
      tester.widget<Pulsante>(find.widgetWithText(Pulsante, 'Scrivi l’indirizzo')).onPressed();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await everythingReachable(tester);
      for (final c in '1.62'.split('')) {
        tester.widget<Lettera>(find.widgetWithText(Lettera, c)).onPressed();
      }
      await tester.pumpAndSettle();
      expect(find.text('192.168.1.62'), findsOneWidget);
      for (final label in ['3', 'Collega']) {
        final key = tester.getRect(find.widgetWithText(Lettera, label));
        expect(key.right <= size.width && key.bottom <= size.height, isTrue, reason: '$label $key');
      }
    });
  }

  testWidgets('se il PC risponde ma non aspetta nessuno, non si dice che manca', (tester) async {
    await start(tester, paired: false);
    state
      ..clearProblem()
      ..link = Link.notFound
      ..answered = true
      ..problem = 'Apri "Aggiungi un dispositivo" sul PC e riprova.';
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    state.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Non trovo il PC'), findsNothing);
    expect(find.text('PC trovato'), findsOneWidget);
  });

  testWidgets('un aggiornamento si installa dalla Home o dal menu', (tester) async {
    await start(tester);
    expect(find.text('Aggiorna SuperExp'), findsNothing);
    state.update = '0.2.0';
    state.clearProblem(); // avvisa le schermate
    await tester.pumpAndSettle();
    await press(tester, GamepadButton.dpadRight);
    await press(tester, GamepadButton.dpadRight);
    final focused = FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<Pulsante>();
    expect(focused?.label, 'Aggiorna SuperExp');
    await press(tester, GamepadButton.start);
    expect(find.descendant(of: find.byType(MenuScreen), matching: find.text('Aggiorna SuperExp')), findsOneWidget);
    expect(find.text('Versione 0.2.0'), findsOneWidget);
  });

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

    testWidgets('ogni riga di ogni scheda si raggiunge e si cambia', (tester) async {
      await openAdvanced(tester);
      for (final rows in [5, 4, 4, 4]) {
        final before = state.streaming;
        await everythingReachable(tester);
        state.setStreaming(before); // cercando, destra e sinistra hanno cambiato i valori
        for (var i = 0; i < 6; i++) {
          await press(tester, GamepadButton.dpadUp);
        }
        for (var i = 0; i < rows; i++) {
          // "Adatta alla rete" e "Immagine senza strappi" partono accese: A le spegne.
          await press(tester, GamepadButton.a);
          await press(tester, GamepadButton.dpadDown);
        }
        await press(tester, GamepadButton.rightBumper);
      }
      expect(
          state.streaming.toJson(),
          const StreamSettings(
            height: 720, fps: 30, codec: VideoCodec.hevc, hdr: true, fullColor: true,
            adapt: false, mbps: 10, protection: Protection.low, smallPackets: true,
            vsync: false, pacing: true, decoder: VideoDecoder.hardware, encoder: Encoder.fast,
            audio: AudioLayout.surround51, audioOnPc: true, swapButtons: true, stats: true,
          ).toJson());
      expect(focused('Risoluzione'), isTrue, reason: 'dopo l’ultima scheda si torna alla prima');
    });

    testWidgets('la spiegazione segue la riga, e dice se il PC va ancora preparato', (tester) async {
      await start(tester, pc: (a) => _FakePc(a, moonlight: _NoMoonlight())..notReady = 'Apri SuperExp sul PC.');
      await press(tester, GamepadButton.back);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.a);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.a);
      await press(tester, GamepadButton.rightBumper);
      expect(find.textContaining('SuperExp misura la rete'), findsOneWidget);
      await press(tester, GamepadButton.dpadDown);
      await press(tester, GamepadButton.dpadDown);
      expect(find.text('Non ancora attiva. Apri SuperExp sul PC.'), findsOneWidget);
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

  group('prova la rete', () {
    Future<_FakePc> openProbe(WidgetTester tester, {Network? Function(_FakePc)? found, Size screen = const Size(2560, 1440), double density = 1}) async {
      await start(tester, screen: screen, density: density, pc: (a) {
        final pc = _FakePc(a, moonlight: _NoMoonlight());
        if (found != null) pc.found = found(pc);
        return pc;
      });
      unawaited(Navigator.of(tester.element(find.byType(BarraAlta))).push(route(const AdvancedScreen())));
      await tester.pumpAndSettle();
      await press(tester, GamepadButton.rightBumper);
      for (var i = 0; i < 4; i++) {
        await press(tester, GamepadButton.dpadDown);
      }
      expect(focused('Prova la rete'), isTrue);
      await press(tester, GamepadButton.a);
      return state as _FakePc;
    }

    testWidgets('mostra a che punto è, poi com’è la rete e che cosa cambia', (tester) async {
      await openProbe(tester);
      expect(find.text('60 Mbps'), findsOneWidget);
      expect(focused('Annulla'), isTrue);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Rete buona'), findsOneWidget);
      expect(find.text('100 Mbps'), findsOneWidget);
      expect(find.text('0,2%'), findsOneWidget);
      expect(find.text('3,4 ms'), findsOneWidget);
      expect(find.textContaining('al massimo 70 Mbps e più protezione'), findsOneWidget);
      expect(focused('Fatto'), isTrue);
      await everythingReachable(tester);
      await press(tester, GamepadButton.b);
      expect(focused('Prova la rete'), isTrue);
    });

    testWidgets('si annulla e, se non riesce, lo spiega', (tester) async {
      final pc = await openProbe(tester, found: (_) => null);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Prova non riuscita'), findsOneWidget);
      expect(find.text('Il PC non risponde.'), findsOneWidget);
      await press(tester, GamepadButton.dpadRight);
      await press(tester, GamepadButton.a);
      expect(focused('Annulla'), isTrue);
      expect(pc.stopped, isFalse);
      await press(tester, GamepadButton.a);
      expect(pc.stopped, isTrue);
      await tester.pump(const Duration(seconds: 1));
    });

    for (final MapEntry(key: name, value: size) in tablets.entries) {
      testWidgets('tutte le regolazioni e la prova ci stanno anche su un tablet $name', (tester) async {
        await openProbe(tester, screen: size * 2, density: 2);
        final bar = tester.getBottomLeft(find.byType(BarraAlta).last).dy;
        void below() => expect(tester.getTopLeft(find.byType(Titolo).last).dy, greaterThanOrEqualTo(bar));
        below();
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        below();
        await everythingReachable(tester);
        await press(tester, GamepadButton.b);
        for (var i = 0; i < 4; i++) {
          below();
          await press(tester, GamepadButton.rightBumper);
        }
      });
    }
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

    for (final size in [const Size(2340, 1080) / phoneDensity, ...tablets.values]) {
      testWidgets('launcher, catalogo e disinstallazione stanno interi anche su ${size.width.round()} x ${size.height.round()}', (tester) async {
        await start(tester, title: 'Il lunghissimo e straordinario viaggio del cavaliere senza nome: edizione definitiva', screen: size * 2, density: 2, pc: (archive) {
          final pc = _FakePc(archive, moonlight: MoonlightAndroid())
            ..launchers = const [epic, steam]
            ..store = [for (var i = 0; i < 9; i++) StoreGame(id: 'negozio:steam:$i', title: 'Il lunghissimo e straordinario viaggio del cavaliere senza nome $i', launcher: 'launcher:steam', cover: '$i', size: 7503421440, description: 'Una frase lunga che racconta il gioco. ' * 8)];
          return pc..games = [for (final g in pc.games) Game(id: g.id, title: g.title, info: g.info, launcher: 'launcher:steam', removable: true)];
        });
        void below() {
          final bar = tester.getBottomLeft(find.byType(BarraAlta).last).dy;
          expect(tester.getTopLeft(find.byType(Titolo).last).dy, greaterThanOrEqualTo(bar));
          // I comandi in basso non devono coprire quello che si può scegliere.
          expect(tester.getBottomLeft(find.byType(Selezionabile).last).dy, lessThanOrEqualTo(tester.getSize(find.byType(SuperExpApp)).height));
        }

        await press(tester, GamepadButton.start);
        await tester.tap(find.text('Installa giochi'));
        await tester.pumpAndSettle();
        below();
        await everythingReachable(tester);
        for (var i = 0; i < 3; i++) {
          await press(tester, GamepadButton.dpadUp);
        }
        await press(tester, GamepadButton.a);
        await everythingReachable(tester);
        await press(tester, GamepadButton.a);
        expect(focused('Installa'), isTrue);
        below();
        for (var i = 0; i < 4; i++) {
          await press(tester, GamepadButton.b);
        }
        await press(tester, GamepadButton.x);
        await press(tester, GamepadButton.x);
        expect(focused('Annulla'), isTrue);
        below();
        await everythingReachable(tester);
        if (size.width < size.height) {
          expect(tester.getTopLeft(find.byType(Titolo).last).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.byType(GameCircle).last).dy), reason: 'il titolo non sta sopra l’immagine');
        }
      });
    }

    testWidgets('un gioco aggiunto a mano non si disinstalla da qui', (tester) async {
      await openSheet(tester, launcher: null);
      expect(find.text('Descrizione'), findsOneWidget);
      expect(find.text('Disinstalla'), findsNothing);
    });
  });
}

class _StreamRefused extends Moonlight {
  @override
  Future<void> check(PairedPc pc) async => throw const StreamProblem('Moonlight non è installato.');
  @override
  Future<SessionStats?> watch(PairedPc pc, StreamSettings settings, Screen screen, Network network) async => null;
  @override
  bool get onComputer => true;
}
