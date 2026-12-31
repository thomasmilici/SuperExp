import 'dart:math';

import 'package:flutter/widgets.dart';

import 'aspetto/componenti.dart';
import 'aspetto/tema.dart';
import 'comandi.dart';
import 'schermate/collega.dart';
import 'schermate/comuni.dart';
import 'schermate/home.dart';
import 'stato.dart';

class SuperExpApp extends StatelessWidget {
  const SuperExpApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => StateScope(
        state: state,
        child: WidgetsApp(
          title: 'SuperExp',
          color: Tema.fondo,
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
class Scaled extends StatelessWidget {
  const Scaled({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scale = min(box.maxWidth / 1920, box.maxHeight / 1080);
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
  void _remember(bool covered) {
    if (covered == _covered) return;
    _covered = covered;
    if (covered) {
      _before = FocusManager.instance.primaryFocus;
    } else {
      final before = _before;
      _before = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => before?.context?.mounted ?? false ? before!.requestFocus() : null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child;
    final state = StateScope.of(context);
    final launching = state.launching, problem = state.paired ? state.problem : null;
    final covered = launching != null || problem != null;
    _remember(covered);
    return Stack(children: [
      ExcludeFocus(excluding: covered, child: child),
      if (launching != null)
        Positioned.fill(
          child: Stack(children: [
            Positioned.fill(child: SfondoGioco(image: state.image(launching.hero), strong: true)),
            Positioned(
              left: Tema.margine, top: 380,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Sto preparando', style: Tema.tenue.copyWith(fontSize: 30)),
                Text(launching.title, style: Tema.titolone),
              ]),
            ),
          ]),
        )
      else if (problem != null)
        Positioned.fill(
          child: PadScreen(
            on: {Pad.b: state.clearProblem},
            hints: const [('A', 'Ho capito')],
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('Qualcosa non va', style: Tema.titolone),
                const SizedBox(height: 16),
                SizedBox(width: 1200, child: Text(problem, style: Tema.tenue.copyWith(fontSize: 30))),
                const SizedBox(height: 48),
                Pulsante('Ho capito', primary: true, autofocus: true, onPressed: state.clearProblem),
              ]),
            ),
          ),
        ),
    ]);
  }
}
