import 'dart:async';

import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../modello.dart';
import '../stato.dart';
import '../streaming.dart';
import 'ritorno.dart';

class StateScope extends InheritedNotifier<AppState> {
  const StateScope({super.key, required AppState state, required super.child}) : super(notifier: state);
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StateScope>()!.notifier!;

  /// Per i comandi: legge lo stato senza seguirne i cambiamenti.
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<StateScope>()!.notifier!;
}

Future<void> open(BuildContext context, Widget screen) => Navigator.of(context).push(route(screen));
void back(BuildContext context) => Navigator.of(context).maybePop();

/// Una schermata nuova si apre dalla voce scelta e si richiude lì.
PageRoute<void> route(Widget screen) {
  final centro = Selezionabile.centro;
  return PageRouteBuilder(
    pageBuilder: (_, _, _) => screen,
    transitionDuration: Tema.media,
    reverseTransitionDuration: const Duration(milliseconds: 300),
    transitionsBuilder: (context, animation, _, child) => MediaQuery.disableAnimationsOf(context)
        ? child
        : AnimatedBuilder(
            animation: animation,
            builder: (_, child) => ClipPath(
              clipBehavior: animation.isCompleted ? Clip.none : Clip.antiAlias,
              clipper: Apertura(centro, Curves.easeInOutCubic.transform(animation.value)),
              child: child,
            ),
            child: child,
          ),
  );
}

/// Un pannello lascia vedere la schermata sotto.
Future<void> openPanel(BuildContext context, Widget panel) => Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      pageBuilder: (_, _, _) => panel,
      transitionDuration: Tema.breve,
      reverseTransitionDuration: Tema.breve,
      transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
    ));

/// Lo schermo su cui si gioca, sempre in orizzontale: un tablet tenuto in verticale si gira quando parte il gioco.
Screen screen() {
  final display = WidgetsBinding.instance.platformDispatcher.views.first.display;
  return Screen(display.size.longestSide.round(), display.size.shortestSide.round(), display.refreshRate);
}

/// Un numero con al più una cifra dopo la virgola.
String shortNumber(double v) => (v < 10 ? v.toStringAsFixed(1) : '${v.round()}').replaceAll('.0', '').replaceAll('.', ',');
String percent(double v) => '${shortNumber(v)}%';

/// Che cosa si chiede al PC su questo schermo, in una riga.
String planLine(AppState state) {
  final settings = state.streaming;
  final plan = settings.on(screen(), state.network), free = settings.on(screen());
  final adapted = plan.height != free.height || plan.fps != free.fps || plan.kbps != free.kbps;
  return 'Su questo schermo: ${heightLabel(plan.height)} a ${plan.fps} fotogrammi, ${plan.mbps} Mbps${adapted ? ', adattati alla tua rete' : ''}.';
}

/// Gioca e, se all'uscita il gioco è rimasto aperto sul PC, chiede che cosa farne.
Future<void> play(BuildContext context, Game game) async {
  final left = await StateScope.read(context).play(game, screen());
  if (left && context.mounted && context.findAncestorWidgetOfExactType<ReturnScreen>() == null) await open(context, ReturnScreen(game));
}

/// Fondo con l'immagine e i colori di un gioco. Con il PC spento perde i colori.
class GameRoom extends StatelessWidget {
  const GameRoom({super.key, required this.game, required this.child, this.veil = 0, this.show = Proiezione.sfondo});
  final Game? game;
  final Widget child;
  final double veil;
  final Proiezione show;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    return Stanza(
      copertina: state.image(game?.cover),
      sfondo: state.image(game?.hero),
      spenta: state.link == Link.offline,
      velo: veil,
      proiezione: show,
      child: child,
    );
  }
}

/// Quando si è giocato, scritto come una frase.
String playedLine(Game game) =>
    game.lastPlayed == null ? 'Non l’hai ancora provato' : 'Giocato ${whenPlayed(game.lastPlayed, DateTime.now()).toLowerCase()}';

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
    final total = state.imagesTotal, ready = state.imagesReady;
    final ok = state.link == Link.connected;
    return BarraAlta(
      ok: ok,
      status: !ok ? 'PC non raggiungibile' : ready < total ? 'Immagini dal PC, $ready di $total' : state.removing != null ? 'Disinstallo ${state.removing!.title}' : isLauncher(state.running) ? 'Launcher aperto sul PC' : state.running != null ? 'Gioco aperto sul PC' : 'PC pronto',
      progress: ok && ready < total ? ready / total : null,
      time: '${now.hour}:${now.minute.toString().padLeft(2, '0')}',
    );
  }
}

/// Installa la versione nuova: si aggiorna da qui, senza passare dal menu. Va mostrato solo quando c’è.
class AggiornaSuperExp extends StatelessWidget {
  const AggiornaSuperExp({super.key});
  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    return Pulsante(state.updating ? 'Aggiorno, un momento' : 'Aggiorna SuperExp', onPressed: state.installNow);
  }
}
