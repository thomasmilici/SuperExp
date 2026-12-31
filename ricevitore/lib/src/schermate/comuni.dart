import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../modello.dart';
import '../stato.dart';
import '../streaming.dart';

class StateScope extends InheritedNotifier<AppState> {
  const StateScope({super.key, required AppState state, required super.child}) : super(notifier: state);
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StateScope>()!.notifier!;

  /// Per i comandi: legge lo stato senza seguirne i cambiamenti.
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<StateScope>()!.notifier!;
}

Future<void> open(BuildContext context, Widget screen) => Navigator.of(context).push(route(screen));
void back(BuildContext context) => Navigator.of(context).maybePop();

PageRoute<void> route(Widget screen) => PageRouteBuilder(
      pageBuilder: (_, _, _) => screen,
      transitionDuration: const Duration(milliseconds: 180),
      transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
    );

void play(BuildContext context, Game game) {
  final display = PlatformDispatcher.instance.views.first.display;
  StateScope.read(context).play(game, Screen(display.size.width.round(), display.size.height.round(), display.refreshRate));
}

/// Anno in fondo a una data scritta da Steam, per esempio "18 apr 2011".
String? year(String? date) => date == null ? null : RegExp(r'\b(19|20)\d\d\b').firstMatch(date)?.group(0);

class StatusBar extends StatefulWidget {
  const StatusBar({super.key});
  @override
  State<StatusBar> createState() => _StatusBarState();
}

class _StatusBarState extends State<StatusBar> {
  late final Timer _clock = Timer.periodic(const Duration(seconds: 5), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final now = DateTime.now();
    final missing = state.imagesTotal - state.imagesReady;
    final ok = state.link == Link.connected;
    return BarraAlta(
      ok: ok,
      status: !ok ? 'PC non raggiungibile' : missing > 0 ? 'Arrivano $missing immagini' : 'PC pronto',
      time: '${now.hour}:${now.minute.toString().padLeft(2, '0')}',
    );
  }
}
