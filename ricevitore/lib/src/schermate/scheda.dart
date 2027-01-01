import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import 'comuni.dart';
import 'launcher.dart';
import 'rapido.dart';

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
        child: Stanza(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              const Titolo('Non è più sul PC', larghezza: 1000),
              const SizedBox(height: 32),
              Text('Questo gioco è stato disinstallato.', style: Tema.grande),
              const SizedBox(height: 56),
              Pulsante('Indietro', autofocus: true, onPressed: () => back(context)),
            ]),
          ),
        ),
      );
    }
    final info = game.info;
    final later = state.shelf.later.contains(game.id), favorite = state.shelf.favorites.contains(game.id);
    final facts = [
      if (info?.developers.isNotEmpty ?? false) ('Sviluppatore', info!.developers.join(', ')),
      if (info?.publishers.isNotEmpty ?? false) ('Editore', info!.publishers.join(', ')),
      if (info?.releaseDate != null) ('Uscita', info!.releaseDate!),
      if (info?.genres.isNotEmpty ?? false) ('Genere', info!.genres.take(2).join(', ')),
      ('Giocato', whenPlayed(game.lastPlayed, DateTime.now())),
    ];
    final removable = game.removable || game.launcher != null;
    return PadScreen(
      on: {
        Pad.b: () => back(context), Pad.quick: () => openPanel(context, const QuickPanel()), Pad.y: () => state.toggleLater(game),
        if (removable) Pad.x: () => open(context, UninstallScreen(game)),
      },
      hints: [('A', 'Scegli'), if (removable) ('X', 'Disinstalla'), ('Y', later ? 'Togli da Gioca dopo' : 'Gioca dopo'), ('B', 'Indietro')],
      child: GameRoom(
        game: game,
        show: Proiezione.copertina,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Tema.margine, 24, Tema.margine, 116),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
                Titolo(game.title, larghezza: 900, corpo: 136),
                if (info?.description != null) ...[
                  const SizedBox(height: 32),
                  SizedBox(width: 900, child: Text(info!.description!, maxLines: 3, overflow: TextOverflow.ellipsis, style: Tema.grande)),
                ],
                const SizedBox(height: 40),
                Row(children: [
                  Pulsante(state.running == game.id ? 'Riprendi' : 'Gioca', gioca: true, autofocus: true, onPressed: () => play(context, game)),
                  const SizedBox(width: 26),
                  Pulsante(later ? 'Togli da Gioca dopo' : 'Metti in Gioca dopo', onPressed: () => state.toggleLater(game)),
                  const SizedBox(width: 26),
                  Pulsante(favorite ? 'Togli dai preferiti' : 'Aggiungi ai preferiti', onPressed: () => state.toggleFavorite(game)),
                ]),
                const SizedBox(height: 60),
                // La colonna si ferma dove comincia la copertina.
                SizedBox(
                  width: 1080,
                  child: Row(children: [
                    if (info?.metacritic != null) ...[
                      _Score(info!.metacritic!),
                      const SizedBox(width: 22),
                      const _Fact('Metacritic', 'su 100'),
                      const SizedBox(width: 54),
                    ],
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _Facts(facts.take(2)),
                        const SizedBox(height: 18),
                        _Facts(facts.skip(2)),
                      ]),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Il voto, grande e nel colore del gioco.
class _Score extends StatelessWidget {
  const _Score(this.value);
  final int value;
  @override
  // Altezza ridotta: le cifre non hanno discendenti e devono poggiare sulla riga dei dati.
  Widget build(BuildContext context) => Text('$value', style: Tema.titolo(128, larghezza: 88, peso: 700, colore: Stanza.of(context).luce).copyWith(height: .74));
}

class _Facts extends StatelessWidget {
  const _Facts(this.facts);
  final Iterable<(String, String)> facts;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Chi ha nomi lunghi lascia spazio agli altri.
        for (final (label, value) in facts) Flexible(child: Padding(padding: const EdgeInsets.only(right: 48), child: _Fact(label, value))),
      ]);
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: Tema.tenue.copyWith(fontSize: 25)),
        const SizedBox(height: 4),
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tema.base.copyWith(fontSize: 30, fontWeight: FontWeight.w700, height: 1.25)),
      ]);
}
