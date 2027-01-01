import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import '../stato.dart';
import 'cerca.dart';
import 'comuni.dart';
import 'scheda.dart';

/// Il nome del catalogo di un launcher.
String storeName(Launcher launcher) => switch (launcher.id) {
      'launcher:xbox' => 'Catalogo Game Pass',
      'launcher:steam' => 'I tuoi giochi Steam',
      _ => 'Giochi di ${launcher.name}',
    };

/// I giochi che si possono installare da un launcher.
class StoreScreen extends StatefulWidget {
  const StoreScreen(this.launcher, {super.key});
  final Launcher launcher;
  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  StoreGame? _selected;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final games = state.storeOf(widget.launcher.id);
    final selected = _selected;
    return PadScreen(
      on: {Pad.b: () => back(context), Pad.y: () => open(context, SearchScreen(store: widget.launcher.id))},
      hints: [('A', games.isEmpty ? 'Indietro' : 'Scheda'), const ('Y', 'Cerca'), const ('B', 'Indietro')],
      child: Stanza(
        copertina: selected == null ? null : state.storeCover(selected),
        spenta: state.link == Link.offline,
        velo: .4,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Padding(
            padding: const EdgeInsets.fromLTRB(Tema.margine, 24, Tema.margine, 0),
            child: Text('${storeName(widget.launcher)}: ${games.length}', style: Tema.base.copyWith(fontSize: 30, fontWeight: FontWeight.w700)),
          ),
          SizedBox(height: 92, child: selected == null ? null : _Heading(selected)),
          Expanded(
            child: games.isEmpty
                // Il PC può cambiare elenco mentre lo si guarda.
                ? Padding(
                    padding: const EdgeInsets.all(Tema.margine),
                    child: Align(alignment: Alignment.topLeft, child: Pulsante('Indietro', autofocus: true, onPressed: () => back(context))),
                  )
                : LayoutBuilder(builder: (context, box) {
                    final columns = ((box.maxWidth - 2 * Tema.margine + 28) / 248).floor();
                    return GridView.builder(
                      padding: const EdgeInsets.fromLTRB(Tema.margine, 28, Tema.margine, 120),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: columns, mainAxisSpacing: 32, crossAxisSpacing: 28, childAspectRatio: 2 / 3),
                      itemCount: games.length,
                      itemBuilder: (context, i) {
                        final game = games[i];
                        return Locandina(
                          key: ValueKey(game.id),
                          title: game.title, image: state.storeCover(game), autofocus: i == 0, segno: game.on(state.games) != null, spenta: state.link == Link.offline,
                          onSelected: () => setState(() => _selected = game),
                          onPressed: () => open(context, StoreGameScreen(game)),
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
  final StoreGame game;

  @override
  Widget build(BuildContext context) {
    final note = game.on(StateScope.of(context).games) != null ? 'È già sul PC.' : game.sizeLabel;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
      child: Row(children: [
        Flexible(child: Text(game.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tema.titolo(66, larghezza: 112).copyWith(height: 1.2))),
        const SizedBox(width: 36),
        if (note != null) Text(note, style: Tema.base),
      ]),
    );
  }
}

/// Un gioco da installare. L'installazione si conferma nel launcher, che si apre sulla TV.
class StoreGameScreen extends StatelessWidget {
  const StoreGameScreen(this.game, {super.key});
  final StoreGame game;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final installed = game.on(state.games);
    final launcher = state.launchers.where((l) => l.id == game.launcher).firstOrNull;
    return PadScreen(
      on: {Pad.b: () => back(context)},
      hints: const [('A', 'Scegli'), ('B', 'Indietro')],
      child: Stanza(
        copertina: state.storeCover(game),
        spenta: state.link == Link.offline,
        proiezione: Tema.stretto(context) ? Proiezione.sfondo : Proiezione.copertina,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Tema.margine, 24, Tema.margine, 116),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.end, children: [
                Titolo(game.title, larghezza: 900, corpo: 136),
                if (game.description != null) ...[
                  const SizedBox(height: 32),
                  SizedBox(width: 900, child: Text(game.description!, maxLines: 4, overflow: TextOverflow.ellipsis, style: Tema.grande)),
                ],
                const SizedBox(height: 40),
                Row(children: [
                  if (installed != null)
                    Pulsante('Apri la scheda', autofocus: true, onPressed: () => open(context, GameScreen(installed.id)))
                  else if (launcher != null)
                    Pulsante('Installa', autofocus: true, onPressed: () => state.install(game, screen()))
                  else
                    Pulsante('Indietro', autofocus: true, onPressed: () => back(context)),
                ]),
                const SizedBox(height: 40),
                SizedBox(
                  width: 1000,
                  child: Text(
                    installed != null
                        ? 'È già sul PC.'
                        : launcher == null
                            ? '${state.pcName} non ha più il launcher per installarlo.'
                            : [
                                if (game.sizeLabel != null) 'Da scaricare: ${game.sizeLabel}.',
                                'Si apre ${launcher.name} sulla TV, e da lì confermi.',
                                if (launcher.id == 'launcher:xbox') 'Serve l’abbonamento a Game Pass.',
                              ].join(' '),
                    style: Tema.base.copyWith(fontSize: 30),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
