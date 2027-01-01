import 'dart:math';

import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import '../stato.dart';
import 'comuni.dart';
import 'libreria.dart';
import 'menu.dart';
import 'rapido.dart';
import 'scheda.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _labels = ['Gioca dopo', 'Tutti', 'Preferiti'];
  int? _tab;

  /// Gioco selezionato nella fila. Se manca, comanda l'ultimo giocato.
  Game? _selected;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final featured = state.featured;
    // Si sceglie una volta sola: aggiungere un gioco non deve cambiare la fila sotto gli occhi.
    final tab = _tab ??= state.later.isEmpty ? 1 : 0;
    final games = [state.later, state.games, state.favorites][tab];
    final selected = _selected ?? featured;
    void go(int step) => setState(() => _tab = (tab + step) % _labels.length);

    // Il posto che avanza in altezza, come su un tablet, va alle locandine. Su un telefono lo cedono alle scritte.
    final Size(:width, :height) = MediaQuery.sizeOf(context);
    final covers = height < 1000 ? 172.0 : min((220 + (height - 1080) * .3).clamp(196.0, 360.0), (width - 2 * Tema.margine) / 3.2);

    return PadScreen(
      on: {
        Pad.menu: () => openPanel(context, const MenuScreen()),
        Pad.quick: () => openPanel(context, const QuickPanel()),
        Pad.left: () => go(-1),
        Pad.right: () => go(1),
        if (selected != null) Pad.x: () => open(context, GameScreen(selected.id)),
        if (selected != null) Pad.y: () => state.toggleLater(selected),
      },
      hints: [('A', 'Gioca'), if (selected != null) ('X', 'Scheda'), if (selected != null) ('Y', state.shelf.later.contains(selected.id) ? 'Togli da Gioca dopo' : 'Gioca dopo')],
      child: GameRoom(
        game: selected,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
              child: featured == null
                  ? const _Empty()
                  : Focus(
                      canRequestFocus: false,
                      skipTraversal: true,
                      onFocusChange: (inside) => inside ? setState(() => _selected = null) : null,
                      child: _Stage(selected!, featured: featured),
                    ),
            ),
          ),
          const SizedBox(height: 26 - Schede.spazio),
          Padding(
            padding: const EdgeInsets.only(left: Tema.margine - 14),
            child: Schede(labels: _labels, active: tab, onChanged: (i) => setState(() => _tab = i)),
          ),
          const SizedBox(height: 28 - Schede.spazio),
          SizedBox(
            height: covers * 1.5,
            child: ListView(
              key: ValueKey(tab),
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
              children: [
                for (final (i, game) in games.indexed)
                  Padding(
                    key: ValueKey(game.id),
                    padding: const EdgeInsets.only(right: 28),
                    child: Locandina(
                      title: game.title, image: state.image(game.cover), width: covers, position: tab == 0 ? i + 1 : null, spenta: state.link == Link.offline,
                      onSelected: () => setState(() => _selected = game),
                      onPressed: () => play(context, game),
                    ),
                  ),
                if (tab != 1) Aggiungi(width: covers, onPressed: () => open(context, LibraryScreen(purpose: tab == 0 ? Purpose.later : Purpose.favorites))),
              ],
            ),
          ),
          const SizedBox(height: 110),
        ]),
      ),
    );
  }
}

/// Titolo del gioco selezionato e comandi dell'ultimo giocato.
class _Stage extends StatelessWidget {
  const _Stage(this.game, {required this.featured});
  final Game game, featured;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final running = state.running == game.id, main = game.id == featured.id;
    final about = [game.info?.genres.firstOrNull, game.info?.developers.firstOrNull, year(game.info?.releaseDate)].nonNulls.join(', ');
    final line = running
        ? 'Aperto sul PC, fermo dove l’hai lasciato'
        : main && game.lastPlayed != null
            ? 'Ultimo gioco, ${whenPlayed(game.lastPlayed, DateTime.now()).toLowerCase()}'
            : about.isEmpty ? playedLine(game) : about;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
      AnimatedSwitcher(
        duration: Tema.media,
        reverseDuration: const Duration(milliseconds: 120),
        switchInCurve: Tema.entrata,
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.bottomLeft, children: [...previous, ?current]),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: AnimatedBuilder(animation: animation, builder: (_, child) => Transform.translate(offset: Offset(-24 * (1 - animation.value), 0), child: child), child: child),
        ),
        child: Column(key: ValueKey(game.id), crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Titolo(game.title, larghezza: 900),
          const SizedBox(height: 22),
          Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tema.base.copyWith(fontSize: 29)),
        ]),
      ),
      const SizedBox(height: 30),
      Row(children: [
        Pulsante(state.running == featured.id ? 'Riprendi' : 'Gioca', gioca: true, autofocus: true, onPressed: () => play(context, featured)),
        const SizedBox(width: 26),
        Pulsante('Scheda', onPressed: () => open(context, GameScreen(featured.id))),
        if (state.update != null) ...[const SizedBox(width: 26), const _Update()],
      ]),
    ]);
  }
}

class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
        const Titolo('Nessun gioco, per ora', larghezza: 1100, corpo: 104),
        const SizedBox(height: 22),
        Text('I giochi installati sul PC compaiono qui da soli.', style: Tema.base.copyWith(fontSize: 29)),
        const SizedBox(height: 30),
        Row(children: [
          Pulsante('Cerca di nuovo', autofocus: true, onPressed: StateScope.of(context).refresh),
          if (StateScope.of(context).update != null) ...[const SizedBox(width: 26), const _Update()],
        ]),
      ]);
}

/// Compare solo quando c'è una versione nuova: si aggiorna da qui, senza passare dal menu.
class _Update extends StatelessWidget {
  const _Update();
  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    return Pulsante(state.updating ? 'Aggiorno, un momento' : 'Aggiorna SuperExp', onPressed: state.installNow);
  }
}
