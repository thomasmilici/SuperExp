import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import 'comuni.dart';
import 'libreria.dart';
import 'menu.dart';
import 'scheda.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _labels = ['Gioca dopo', 'Tutti', 'Preferiti'];
  int? _tab;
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

    return PadScreen(
      menuLabel: state.update == null ? 'Menu' : 'Menu: aggiornamento disponibile',
      on: {
        Pad.menu: () => open(context, const MenuScreen()),
        Pad.left: () => go(-1),
        Pad.right: () => go(1),
        if (selected != null) Pad.x: () => open(context, GameScreen(selected.id)),
        if (selected != null) Pad.y: () => state.toggleLater(selected),
      },
      hints: [('A', 'Gioca'), if (selected != null) ('X', 'Scheda'), if (selected != null) ('Y', state.shelf.later.contains(selected.id) ? 'Togli da Gioca dopo' : 'Gioca dopo')],
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const StatusBar(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
          child: featured == null ? const _Empty() : _Featured(featured, onSelected: () => setState(() => _selected = featured)),
        ),
        const SizedBox(height: 32),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
          child: Schede(labels: _labels, active: tab, onChanged: (i) => setState(() => _tab = i)),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 322,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(Tema.margine, 11, Tema.margine, 11),
            children: [
              for (final (i, game) in games.indexed)
                Padding(
                  key: ValueKey(game.id),
                  padding: const EdgeInsets.only(right: 24),
                  child: Selezionabile(
                    onSelected: () => setState(() => _selected = game),
                    onPressed: () => play(context, game),
                    child: Locandina(title: game.title, image: state.image(game.cover), width: 200, height: 300, position: tab == 0 ? i + 1 : null),
                  ),
                ),
              if (tab != 1)
                Selezionabile(
                  onPressed: () => open(context, LibraryScreen(purpose: tab == 0 ? Purpose.later : Purpose.favorites)),
                  child: Container(
                    width: 200,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Tema.superficie, borderRadius: BorderRadius.circular(Tema.raggio)),
                    child: Text('Aggiungi\nun gioco', textAlign: TextAlign.center, style: Tema.tenue),
                  ),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _Featured extends StatelessWidget {
  const _Featured(this.game, {required this.onSelected});
  final Game game;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final open_ = state.running == game.id;
    final logo = state.image(game.logo);
    final studio = [game.info?.developers.firstOrNull, year(game.info?.releaseDate)].nonNulls.join(', ');
    return ClipRRect(
      borderRadius: BorderRadius.circular(Tema.raggioGrande),
      child: SizedBox(
        height: 450,
        width: double.infinity,
        child: Stack(children: [
          Positioned.fill(child: SfondoGioco(image: state.image(game.hero))),
          Positioned(
            left: 52, top: 40, bottom: 52, width: 900,
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onFocusChange: (inside) => inside ? onSelected() : null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(open_ ? 'Aperto sul PC' : 'Ultimo gioco', style: Tema.tenue),
                const SizedBox(height: 8),
                if (logo != null)
                  Semantics(label: game.title, child: SizedBox(height: 120, width: 560, child: Image.file(logo, fit: BoxFit.contain, alignment: Alignment.centerLeft)))
                else
                  Text(game.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tema.titolone),
                const SizedBox(height: 12),
                Text([whenPlayed(game.lastPlayed, DateTime.now()), if (studio.isNotEmpty) studio].join('\n'), style: Tema.tenue),
                const Spacer(),
                Row(children: [
                  Pulsante(open_ ? 'Riprendi' : 'Gioca', primary: true, autofocus: true, onPressed: () => play(context, game)),
                  const SizedBox(width: 28),
                  Pulsante('Scheda', onPressed: () => open(context, GameScreen(game.id))),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 450,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Nessun gioco, per ora', style: Tema.titolo),
          const SizedBox(height: 12),
          Text('I giochi installati sul PC compaiono qui da soli.', style: Tema.tenue),
          const SizedBox(height: 36),
          Pulsante('Aggiorna', primary: true, autofocus: true, onPressed: StateScope.of(context).refresh),
        ]),
      );
}
