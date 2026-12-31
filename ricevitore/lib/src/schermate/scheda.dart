import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import 'comuni.dart';

class GameScreen extends StatelessWidget {
  const GameScreen(this.gameId, {super.key});
  final String gameId;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final game = state.games.where((g) => g.id == gameId).firstOrNull;
    if (game == null) {
      return PadScreen(
        on: {Pad.b: () => back(context)},
        hints: const [('A', 'Indietro')],
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Questo gioco non è più sul PC.', style: Tema.titolo),
            const SizedBox(height: 36),
            Pulsante('Indietro', primary: true, autofocus: true, onPressed: () => back(context)),
          ]),
        ),
      );
    }
    final info = game.info;
    final later = state.shelf.later.contains(game.id), favorite = state.shelf.favorites.contains(game.id);
    final facts = [
      if (info?.metacritic != null) ('Metacritic', '${info!.metacritic} su 100'),
      if (info?.developers.isNotEmpty ?? false) ('Sviluppatore', info!.developers.join(', ')),
      if (info?.publishers.isNotEmpty ?? false) ('Editore', info!.publishers.join(', ')),
      if (info?.releaseDate != null) ('Uscita', info!.releaseDate!),
      if (info?.genres.isNotEmpty ?? false) ('Genere', info!.genres.join(', ')),
      ('Giocato', whenPlayed(game.lastPlayed, DateTime.now())),
    ];
    return PadScreen(
      on: {Pad.b: () => back(context), Pad.y: () => state.toggleLater(game)},
      hints: [('A', 'Scegli'), ('Y', later ? 'Togli da Gioca dopo' : 'Gioca dopo'), ('B', 'Indietro')],
      child: Stack(children: [
        Positioned.fill(child: SfondoGioco(image: state.image(game.hero), strong: true)),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Tema.margine, 14, Tema.margine, 48),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Locandina(title: game.title, image: state.image(game.cover), width: 420, height: 630),
                const SizedBox(width: 64),
                SizedBox(
                  width: 1000,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(game.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tema.titolone.copyWith(fontSize: 68)),
                    if (info?.description != null) ...[
                      const SizedBox(height: 12),
                      Text(info!.description!, maxLines: 4, overflow: TextOverflow.ellipsis, style: Tema.tenue),
                    ],
                    const SizedBox(height: 20),
                    for (final (label, value) in facts) _Fact(label, value),
                    const Spacer(),
                    Row(children: [
                      Pulsante(state.running == game.id ? 'Riprendi' : 'Gioca', primary: true, autofocus: true, onPressed: () => play(context, game)),
                      const SizedBox(width: 28),
                      Pulsante(later ? 'Togli da Gioca dopo' : 'Gioca dopo', onPressed: () => state.toggleLater(game)),
                      const SizedBox(width: 28),
                      Pulsante(favorite ? 'Togli dai preferiti' : 'Preferito', onPressed: () => state.toggleFavorite(game)),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ]),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Tema.selezionato))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 240, child: Text(label, style: Tema.tenue)),
          Expanded(child: Text(value, maxLines: 2, overflow: TextOverflow.ellipsis)),
        ]),
      );
}
