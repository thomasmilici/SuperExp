import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/scelte.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import '../stato.dart';
import 'avvio.dart';
import 'comuni.dart';
import 'negozio.dart';

/// I negozi installati sul PC. Si aprono sulla TV, e lì si sfoglia, si installa e si disinstalla.
class LaunchersScreen extends StatelessWidget {
  const LaunchersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final launchers = state.launchers;
    final some = launchers.isNotEmpty;
    final narrow = Tema.stretto(context);
    final stores = [...launchers.where((l) => state.storeOf(l.id).isNotEmpty)];
    return PadScreen(
      on: {Pad.b: () => back(context)},
      hints: [('A', some ? 'Apri' : 'Indietro'), const ('B', 'Indietro')],
      child: Stanza(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Tema.margine, 52, Tema.margine, 84),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Titolo('Installa giochi', larghezza: 820, corpo: 84),
                const SizedBox(height: 18),
                if (!some) ...[
                  SizedBox(
                    width: 1100,
                    child: Text(
                      state.link == Link.connected
                          ? 'Non trovo negozi da aprire. Installane uno sul PC, per esempio Steam o l’app Xbox. Serve anche la versione nuova di SuperExp sul PC.'
                          : '${state.pcName} non risponde. Accendilo e riprova.',
                      style: Tema.grande,
                    ),
                  ),
                  const SizedBox(height: 56),
                  Pulsante('Indietro', autofocus: true, onPressed: () => back(context)),
                ] else ...[
                  Text('Il negozio si apre qui, sulla TV. Quello che installi compare da solo nella libreria.', style: Tema.base.copyWith(fontSize: 30)),
                  const SizedBox(height: 36),
                  Expanded(
                    child: Flex(direction: narrow ? Axis.vertical : Axis.horizontal, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Flexible(
                        flex: narrow ? 1 : 0,
                        child: SizedBox(
                          width: 820,
                          // La voce accesa è un po' più larga: il margine evita che venga tagliata.
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(0, 4, 24, 40),
                            child: Column(children: [
                              for (final l in stores)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Opzione(
                                    storeName(l),
                                    key: ValueKey('catalogo ${l.id}'),
                                    note: '${state.storeOf(l.id).length} giochi da sfogliare qui',
                                    autofocus: l == stores.first,
                                    onPressed: () => open(context, StoreScreen(l)),
                                  ),
                                ),
                              for (final (i, l) in launchers.indexed) ...[
                                if (i > 0) const SizedBox(height: 14),
                                Opzione(
                                  l.name,
                                  key: ValueKey(l.id),
                                  note: l.usesPad ? 'Si usa già con il controller' : 'Il controller muove il puntatore',
                                  autofocus: i == 0 && stores.isEmpty,
                                  onPressed: () => state.openLauncher(l, screen()),
                                ),
                              ],
                            ]),
                          ),
                        ),
                      ),
                      if (narrow) const _Comandi() else ...const [SizedBox(width: 90), Expanded(child: _Comandi())],
                    ]),
                  ),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Come si usa un negozio pensato per il mouse.
class _Comandi extends StatelessWidget {
  const _Comandi();

  static const _rows = [
    ('Levetta sinistra', 'muove il puntatore'),
    ('A', 'fa clic'),
    ('Levetta destra', 'scorre la pagina'),
    ('Y', 'apre la tastiera'),
    ('B', 'chiude un avviso'),
    ('L1', 'torna alla pagina prima'),
    ('Levetta premuta', 'accende o spegne il puntatore'),
  ];

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Quando c’è il puntatore', style: Tema.base.copyWith(fontSize: 30, fontWeight: FontWeight.w700)),
        const SizedBox(height: 18),
        for (final (key, what) in _rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: key, style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: '  $what'),
            ]), style: Tema.base),
          ),
        const SizedBox(height: 18),
        Text('Per tornare qui tieni premuti insieme Menu, View, L1 e R1.', style: Tema.base.copyWith(fontWeight: FontWeight.w700)),
      ]);
}

/// Conferma prima di togliere un gioco dal PC. La voce già accesa è quella che non toglie nulla.
class UninstallScreen extends StatelessWidget {
  const UninstallScreen(this.game, {super.key});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context), route = ModalRoute.of(context)!;
    final launcher = state.launchers.where((l) => l.id == game.launcher).firstOrNull;
    final removing = state.removing?.id == game.id, narrow = Tema.stretto(context);
    if (state.games.every((g) => g.id != game.id) && state.launching == null && route.isCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && route.isCurrent) back(context);
      });
    }
    return PadScreen(
      on: {Pad.b: () => back(context)},
      hints: const [('A', 'Scegli'), ('B', 'Indietro')],
      child: GameRoom(
        game: game,
        show: Proiezione.alone,
        child: Stack(children: [
          Positioned.fromRect(rect: GameCircle.place(context), child: GameCircle(game)),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const StatusBar(),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Tema.margine, 12, Tema.margine, 90),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: narrow ? MainAxisAlignment.end : MainAxisAlignment.center, children: [
                  Titolo(game.title, larghezza: 800, corpo: 104),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: 800,
                    child: Text(
                      removing ? 'Lo sto disinstallando…' : 'Vuoi disinstallarlo dal PC? Per rigiocarlo andrà scaricato di nuovo.',
                      style: Tema.grande,
                    ),
                  ),
                  const SizedBox(height: 36),
                  SizedBox(
                    width: 760,
                    child: Column(children: [
                      Opzione(removing ? 'Torna alla scheda' : 'Annulla', note: removing ? 'Continua da solo' : 'Il gioco resta dov’è', autofocus: true, onPressed: () => back(context)),
                      const SizedBox(height: 14),
                      if (game.removable)
                        Opzione('Disinstalla', note: state.running == game.id ? 'È aperto: prima va chiuso' : 'Si libera lo spazio sul PC', onPressed: () => state.uninstall(game))
                      else if (launcher != null)
                        Opzione('Apri ${launcher.name}', note: 'Lo disinstalli e confermi da lì', onPressed: () => state.openLauncher(launcher, screen(), page: game)),
                    ]),
                  ),
                ]),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
