import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import '../stato.dart';
import 'comuni.dart';
import 'rapido.dart';
import 'scheda.dart';

/// Perché si è aperta la libreria: giocare, oppure scegliere giochi per una raccolta.
enum Purpose { play, later, favorites }

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, this.purpose = Purpose.play});
  final Purpose purpose;
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  Game? _selected;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final choosing = widget.purpose != Purpose.play;
    bool chosen(Game g) => switch (widget.purpose) {
          Purpose.play => false,
          Purpose.later => state.shelf.later.contains(g.id),
          Purpose.favorites => state.shelf.favorites.contains(g.id),
        };
    void press(Game g) => switch (widget.purpose) {
          Purpose.play => play(context, g),
          Purpose.later => state.toggleLater(g),
          Purpose.favorites => state.toggleFavorite(g),
        };
    final selected = _selected;
    return PadScreen(
      on: {
        Pad.b: () => back(context),
        if (!choosing) Pad.quick: () => openPanel(context, const QuickPanel()),
        if (selected != null) Pad.x: () => open(context, GameScreen(selected.id)),
        if (selected != null && !choosing) Pad.y: () => state.toggleLater(selected),
      },
      hints: [
        ('A', selected != null && chosen(selected) ? 'Togli' : choosing ? 'Aggiungi' : 'Gioca'),
        ('X', 'Scheda'),
        if (!choosing) ('Y', selected != null && state.shelf.later.contains(selected.id) ? 'Togli da Gioca dopo' : 'Gioca dopo'),
        ('B', 'Indietro'),
      ],
      child: GameRoom(
        game: selected,
        veil: .4,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Padding(
            padding: const EdgeInsets.fromLTRB(Tema.margine, 24, Tema.margine, 0),
            child: Text(
              switch (widget.purpose) { Purpose.play => 'Libreria', Purpose.later => 'Scegli i giochi per dopo', Purpose.favorites => 'Scegli i preferiti' },
              style: Tema.base.copyWith(fontSize: 30, fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(height: 92, child: selected == null ? null : _Heading(selected)),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final columns = ((box.maxWidth - 2 * Tema.margine + 28) / 248).floor();
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(Tema.margine, 28, Tema.margine, 120),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisSpacing: 32, crossAxisSpacing: 28, childAspectRatio: 2 / 3),
                itemCount: state.games.length,
                itemBuilder: (context, i) {
                  final game = state.games[i];
                  return Locandina(
                    key: ValueKey(game.id),
                    title: game.title, image: state.image(game.cover), autofocus: i == 0, segno: chosen(game), spenta: state.link == Link.offline, dueTocchi: !choosing,
                    onSelected: () => setState(() => _selected = game),
                    onPressed: () => press(game),
                  );
                },
              );
            }),
          ),
        ]),
      ),
    );
  }
}

/// Il gioco selezionato, in una riga sopra la griglia.
class _Heading extends StatelessWidget {
  const _Heading(this.game);
  final Game game;

  @override
  Widget build(BuildContext context) {
    final score = game.info?.metacritic;
    final facts = [game.info?.genres.firstOrNull, playedLine(game)].nonNulls.join('. ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
      child: Row(children: [
        Flexible(child: Text(game.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tema.titolo(66, larghezza: 112).copyWith(height: 1.2))),
        const SizedBox(width: 36),
        Text.rich(
          TextSpan(text: '$facts.', children: [
            if (score != null) TextSpan(text: '  $score', style: Tema.titolo(34, larghezza: 88, peso: 700, colore: Stanza.of(context).luce)),
            if (score != null) const TextSpan(text: ' su Metacritic'),
          ]),
          style: Tema.base,
        ),
      ]),
    );
  }
}
