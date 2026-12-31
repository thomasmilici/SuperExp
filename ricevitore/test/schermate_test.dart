import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamepads/gamepads.dart';
import 'package:superexp/src/app.dart';
import 'package:superexp/src/archivio.dart';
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

  // Con i caratteri veri: quelli finti dei test hanno larghezze diverse e nascondono i testi troppo lunghi.
  setUpAll(() async {
    for (final (family, file) in [('Manrope', 'Manrope'), ('JetBrains Mono', 'JetBrainsMono')]) {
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

  Future<void> start(WidgetTester tester, {int games = 3, bool paired = true}) async {
    final archive = Archive(folder.path);
    if (paired) archive.write('pc', const PairedPc(address: '127.0.0.1', port: 1, name: 'PC', fingerprint: '', token: '').toJson());
    archive.write('libreria', {
      'revision': 'r',
      'games': [
        for (var i = 0; i < games; i++)
          Game(
            id: 'steam:$i',
            title: 'Gioco $i',
            lastPlayed: i == 1 ? DateTime.now() : null,
            info: const GameInfo(description: 'Descrizione', developers: ['Studio'], releaseDate: '1 gen 2020', metacritic: 90),
          ).toJson(),
      ],
    });
    state = AppState(archive);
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
    expect(find.text('Ultimo gioco'), findsOneWidget);
    expect(state.featured!.title, 'Gioco 1');
    expect(FocusManager.instance.primaryFocus!.context!.findAncestorWidgetOfExactType<Stack>(), isNotNull);
    await press(tester, GamepadButton.dpadRight);
    await press(tester, GamepadButton.a);
    expect(find.text('90 su 100'), findsOneWidget);
    expect(find.text('Studio'), findsOneWidget);
    await press(tester, GamepadButton.b);
    expect(find.text('Ultimo gioco'), findsOneWidget);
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
    await press(tester, GamepadButton.dpadDown);
    await press(tester, GamepadButton.a);
    expect(state.quality, Quality.fast);
    expect(AppState(Archive(folder.path)).quality, Quality.fast);
    await press(tester, GamepadButton.b);
    await press(tester, GamepadButton.start);
    expect(find.text('Ultimo gioco'), findsOneWidget);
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
}
