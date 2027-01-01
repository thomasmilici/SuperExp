import 'dart:math';

import 'package:flutter/widgets.dart';

import 'android.dart';
import 'aspetto/tema.dart';
import 'schermate/avvio.dart';
import 'schermate/collega.dart';
import 'schermate/comuni.dart';
import 'schermate/home.dart';
import 'schermate/moonlight.dart';
import 'stato.dart';

class SuperExpApp extends StatelessWidget {
  const SuperExpApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => StateScope(
        state: state,
        child: WidgetsApp(
          title: 'SuperExp',
          color: Tinte.neutre.fondo,
          debugShowCheckedModeBanner: false,
          textStyle: Tema.base,
          pageRouteBuilder: <T>(settings, builder) => PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
          home: const _Start(),
          builder: (context, child) => Scaled(child: _Overlay(child: child!)),
        ),
      );
}

class _Start extends StatelessWidget {
  const _Start();
  @override
  Widget build(BuildContext context) => StateScope.of(context).paired ? const HomeScreen() : const ConnectScreen();
}

/// Le schermate sono pensate per 1920x1080 e si ingrandiscono con lo schermo, così dal divano si legge sempre uguale.
///
/// Un telefono è molto più piccolo di quanto sia vicino: lì tutto cresce di un ottavo e si rinuncia allo spazio vuoto.
class Scaled extends StatelessWidget {
  const Scaled({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        // Le TV Android dichiarano 540 punti di altezza, i telefoni meno di 480.
        final design = box.biggest.shortestSide < 500 ? const Size(1706, 960) : const Size(1920, 1080);
        final scale = min(box.maxWidth / design.width, box.maxHeight / design.height);
        if (scale <= 0) return const SizedBox();
        final size = Size(box.maxWidth / scale, box.maxHeight / scale);
        return FittedBox(
          fit: BoxFit.fill,
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(size: size, textScaler: TextScaler.noScaling),
            child: SizedBox.fromSize(size: size, child: child),
          ),
        );
      });
}

/// Attesa durante l'avvio e messaggi: stanno sopra a qualsiasi schermata.
class _Overlay extends StatefulWidget {
  const _Overlay({required this.child});
  final Widget child;
  @override
  State<_Overlay> createState() => _OverlayState();
}

class _OverlayState extends State<_Overlay> {
  bool _covered = false;
  FocusNode? _before;

  // Quando la copertura sparisce la selezione deve tornare dov'era, altrimenti il controller non muove più nulla.
  // Se nel frattempo si è aperta un'altra schermata, la selezione è già lì.
  void _remember(bool covered) {
    if (covered == _covered) return;
    _covered = covered;
    if (covered) {
      _before = FocusManager.instance.primaryFocus;
    } else {
      final before = _before;
      _before = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = before?.context;
        if (context != null && context.mounted && (ModalRoute.isCurrentOf(context) ?? true)) before!.requestFocus();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    final state = StateScope.of(context);
    final moonlight = state.moonlight;
    final launching = state.launching, problem = state.paired ? state.problem : null;
    final covered = launching != null || problem != null;
    _remember(covered);
    return Stack(fit: StackFit.expand, children: [
      ExcludeFocus(excluding: covered, child: child),
      if (launching != null)
        LaunchScreen(launching)
      else if (problem != null && state.setup && moonlight is MoonlightAndroid)
        MoonlightScreen(moonlight, problem: problem, onClose: state.clearProblem)
      else if (problem != null)
        ProblemScreen(problem),
    ]);
  }
}
