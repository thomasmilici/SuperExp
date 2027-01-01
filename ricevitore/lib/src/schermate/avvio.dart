import 'dart:math';
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import 'comuni.dart';

/// Mentre il gioco si prepara, una luce si apre dalla voce scelta e fa entrare la sua immagine.
///
/// Dopo l'apertura resta tutto fermo: questa schermata rimane dietro al gioco per tutta la partita
/// e non deve far lavorare la scheda grafica.
class LaunchScreen extends StatelessWidget {
  const LaunchScreen(this.game, {super.key});
  final Game game;

  @override
  Widget build(BuildContext context) {
    final partenza = Selezionabile.centro, arrivo = GameCircle.place(context), stretto = Tema.stretto(context);
    final launcher = isLauncher(game.id);
    return GameRoom(
      game: game,
      show: Proiezione.alone,
      child: Stack(children: [
        TweenAnimationBuilder(
          tween: Tween<double>(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Tema.lunga,
          curve: Tema.entrata,
          builder: (context, t, child) => Positioned.fromRect(
            rect: Rect.fromCircle(center: Offset.lerp(partenza, arrivo.center, t)!, radius: lerpDouble(15, arrivo.width / 2, t)!),
            child: child!,
          ),
          child: GameCircle(game),
        ),
        Positioned(
          left: Tema.margine, top: stretto ? arrivo.bottom + 60 : 0, bottom: 0, width: 800,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: stretto ? MainAxisAlignment.start : MainAxisAlignment.center, children: [
            Text(launcher ? 'Sto aprendo' : 'Sto preparando', style: Tema.grande),
            const SizedBox(height: 10),
            Titolo(game.title, larghezza: 760, corpo: 112),
            const SizedBox(height: 32),
            Text(launcher ? 'Per tornare qui tieni premuti insieme Menu, View, L1 e R1.' : 'Il gioco si apre da solo appena è pronto.', style: Tema.grande),
          ]),
        ),
      ]),
    );
  }
}

/// L'immagine del gioco dentro il cerchio di luce.
class GameCircle extends StatelessWidget {
  const GameCircle(this.game, {super.key});
  final Game game;

  /// A destra del testo. Su uno schermo più alto che largo sopra, nello spazio che il testo lascia, oppure da nessuna parte.
  static Rect place(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (!Tema.stretto(context)) return Rect.fromCircle(center: Offset(min(1370, size.width - 336), size.height / 2), radius: 330);
    const sopra = 130.0, sotto = 850.0;
    final raggio = min(330.0, (size.height - sopra - sotto) / 2 - 20);
    return Rect.fromCircle(center: Offset(size.width / 2, sopra + (size.height - sopra - sotto) / 2), radius: raggio < 90 ? 0 : raggio);
  }

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final foto = state.image(game.hero) ?? state.image(game.cover);
    return ClipOval(
      child: ColoredBox(
        color: Stanza.of(context).luce,
        child: foto == null
            ? null
            : Image.file(
                foto,
                fit: BoxFit.cover, alignment: const Alignment(.42, 0), filterQuality: FilterQuality.medium,
                // Finché l'immagine non è letta si vede la luce, poi il gioco affiora.
                frameBuilder: (_, child, frame, _) => AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: Tema.media, child: child),
                errorBuilder: (_, _, _) => const SizedBox(),
              ),
      ),
    );
  }
}

/// Qualcosa è andato storto: si spiega cosa e si torna dov'eri.
class ProblemScreen extends StatelessWidget {
  const ProblemScreen(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    return PadScreen(
      on: {Pad.b: state.clearProblem},
      hints: const [('A', 'Ho capito')],
      child: Stanza(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                const Titolo('Qualcosa non va', larghezza: 1000),
                const SizedBox(height: 32),
                SizedBox(width: 1000, child: Text(text, style: Tema.grande)),
                const SizedBox(height: 56),
                Pulsante('Ho capito', autofocus: true, onPressed: state.clearProblem),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
