import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/scelte.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import 'avvio.dart';
import 'comuni.dart';
import 'rapido.dart';

/// Si è usciti dallo streaming ma il gioco è ancora aperto sul PC: si decide che cosa farne.
/// Quando il gioco si chiude, da qui o dal PC, si torna alla schermata di prima.
class ReturnScreen extends StatelessWidget {
  const ReturnScreen(this.game, {super.key});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context), route = ModalRoute.of(context)!;
    if (state.running != game.id && state.launching == null && state.problem == null && route.isCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && route.isCurrent) back(context);
      });
    }
    return PadScreen(
      on: {Pad.b: () => back(context), Pad.quick: () => openPanel(context, const QuickPanel())},
      hints: const [('A', 'Scegli'), ('B', 'Home')],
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
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: Tema.stretto(context) ? MainAxisAlignment.end : MainAxisAlignment.center, children: [
                  Titolo(game.title, larghezza: 800, corpo: 104),
                  const SizedBox(height: 14),
                  Text(state.closing ? 'si sta chiudendo…' : 'è ancora aperto sul PC, fermo dove l’hai lasciato.', style: Tema.grande),
                  const SizedBox(height: 36),
                  SizedBox(
                    width: 760,
                    child: Column(children: [
                      Opzione('Riprendi', note: 'Torni nel gioco in pochi secondi', autofocus: true, onPressed: () => state.closing ? null : play(context, game)),
                      const SizedBox(height: 14),
                      Opzione('Lascia aperto', note: 'Guardi la libreria, il gioco resta acceso', onPressed: () => back(context)),
                      const SizedBox(height: 14),
                      Opzione('Chiudi il gioco', note: 'Quello che non hai salvato si perde', onPressed: state.closeGame),
                      const SizedBox(height: 14),
                      Opzione('Sospendi il PC', note: 'Si risveglia dal PC e ritrovi il gioco, se lo permette', onPressed: state.sleepPc),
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
