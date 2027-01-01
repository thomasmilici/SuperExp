import 'dart:async';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepads/gamepads.dart';
import 'package:superexp/src/android.dart';
import 'package:superexp/src/app.dart';
import 'package:superexp/src/archivio.dart';
import 'package:superexp/src/aspetto/componenti.dart';
import 'package:superexp/src/aspetto/tema.dart';
import 'package:superexp/src/comandi.dart';
import 'package:superexp/src/modello.dart';
import 'package:superexp/src/pc.dart';
import 'package:superexp/src/stato.dart';
import 'package:superexp/src/streaming.dart';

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

  Future<void> start(WidgetTester tester, {int games = 3, bool paired = true, String title = 'Gioco', Moonlight? moonlight, Size screen = const Size(2560, 1440), double density = 1}) async {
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
    state = AppState(archive, moonlight: moonlight ?? _NoMoonlight());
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
      await start(tester, games: 8, title: title, moonlight: MoonlightAndroid(), screen: phone, density: phoneDensity);
      final stage = tester.getTopLeft(find.byType(Titolo).first).dy, bar = tester.getBottomLeft(find.byType(BarraAlta).first).dy;
      expect(stage, greaterThanOrEqualTo(bar));
      await press(tester, GamepadButton.x);
      expect(tester.getTopLeft(find.byType(Titolo).first).dy, greaterThanOrEqualTo(bar));
      await press(tester, GamepadButton.b);
      for (final label in ['Libreria', 'Moonlight']) {
        await press(tester, GamepadButton.start);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        await press(tester, GamepadButton.b);
        await press(tester, GamepadButton.b);
      }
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

  testWidgets('con il dito il primo tocco sceglie il gioco, il secondo lo avvia', (tester) async {
    await start(tester);
    final cover = find.byWidgetPredicate((w) => w is Locandina && w.title == 'Gioco 2');
    await tester.tap(cover);
    await tester.pumpAndSettle();
    expect(started, isEmpty);
    await press(tester, GamepadButton.y);
    expect(state.later.single.title, 'Gioco 2');
    await tester.tap(cover);
    await tester.pumpAndSettle();
    expect(started, ['steam:2']);
  });

  testWidgets('su Android senza Moonlight si spiega come prepararlo, e si torna al gioco', (tester) async {
    final asked = <String>[];
    var installed = false;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('superexp/android'), (call) async {
      asked.add(call.method);
      return call.method == 'moonlight' && installed ? 'com.limelight' : null;
    });
    await start(tester, moonlight: MoonlightAndroid());
    await press(tester, GamepadButton.a);
    expect(find.text('Installa Moonlight'), findsOneWidget);
    await press(tester, GamepadButton.a);
    expect(asked.last, 'getMoonlight');

    // Al ritorno dal negozio la schermata se ne accorge da sola.
    installed = true;
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
    expect(find.text('Apri Moonlight'), findsOneWidget);
    await press(tester, GamepadButton.dpadRight);
    await press(tester, GamepadButton.a);
    expect(find.text('Apri Moonlight'), findsNothing);
    await press(tester, GamepadButton.y);
    expect(state.later, isNotEmpty);
  });

  testWidgets('su Android la qualità rimanda a Moonlight, che ha le sue impostazioni', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('superexp/android'), (call) async => call.method == 'moonlight' ? 'com.limelight' : null);
    await start(tester, moonlight: MoonlightAndroid());
    await press(tester, GamepadButton.start);
    expect(find.text('Qualità dello streaming'), findsNothing);
    await tester.tap(find.text('Moonlight'));
    await tester.pumpAndSettle();
    expect(find.text('Apri Moonlight'), findsOneWidget);
    expect(find.textContaining('risoluzione'), findsOneWidget);
    await press(tester, GamepadButton.b);
    expect(find.text('Moonlight'), findsOneWidget);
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

  testWidgets('dal controller si raggiunge ogni voce di ogni schermata', (tester) async {
    await start(tester, games: 5);
    await everythingReachable(tester);
    await press(tester, GamepadButton.leftBumper);
    await everythingReachable(tester);
    await press(tester, GamepadButton.start);
    await everythingReachable(tester);
    for (final label in ['Libreria', 'Qualità dello streaming']) {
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
}

class _NoMoonlight extends Moonlight {
  @override
  Future<void> check(PairedPc pc) async => throw const StreamProblem('Moonlight non è installato.');
  @override
  Future<void> watch(PairedPc pc, Quality quality, Screen screen) async {}
}
