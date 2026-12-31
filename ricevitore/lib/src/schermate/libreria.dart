import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import 'comuni.dart';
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
        if (selected != null) Pad.x: () => open(context, GameScreen(selected.id)),
        if (selected != null && !choosing) Pad.y: () => state.toggleLater(selected),
      },
      hints: [('A', choosing ? 'Aggiungi o togli' : 'Gioca'), ('X', 'Scheda'), if (!choosing) ('Y', 'Gioca dopo'), ('B', 'Indietro')],
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const StatusBar(),
        Padding(
          padding: const EdgeInsets.fromLTRB(Tema.margine, 0, Tema.margine, 14),
          child: Text(switch (widget.purpose) { Purpose.play => 'Libreria', Purpose.later => 'Scegli i giochi per dopo', Purpose.favorites => 'Scegli i preferiti' }, style: Tema.titolo),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(Tema.margine, 11, Tema.margine, 40),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 290, mainAxisSpacing: 28, crossAxisSpacing: 24, childAspectRatio: 2 / 3),
            itemCount: state.games.length,
            itemBuilder: (context, i) {
              final game = state.games[i];
              return Selezionabile(
                key: ValueKey(game.id),
                autofocus: i == 0,
                onSelected: () => setState(() => _selected = game),
                onPressed: () => press(game),
                child: Stack(fit: StackFit.expand, children: [
                  Locandina(title: game.title, image: state.image(game.cover)),
                  if (chosen(game))
                    Positioned(
                      right: 14, top: 14,
                      child: Container(
                        width: 48, height: 48,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: Tema.barra, borderRadius: BorderRadius.circular(6)),
                        child: const Spunta(),
                      ),
                    ),
                ]),
              );
            },
          ),
        ),
      ]),
    );
  }
}
