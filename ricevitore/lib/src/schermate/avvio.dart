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

  static const _centro = Offset(1370, 540);
  static const _raggio = 330.0;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final foto = state.image(game.hero) ?? state.image(game.cover);
    final partenza = Selezionabile.centro;
    return GameRoom(
      game: game,
      show: Proiezione.alone,
      child: Stack(children: [
        TweenAnimationBuilder(
          tween: Tween<double>(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Tema.lunga,
          curve: Tema.entrata,
          builder: (context, t, child) => Positioned.fromRect(
            rect: Rect.fromCircle(center: Offset.lerp(partenza, _centro, t)!, radius: lerpDouble(15, _raggio, t)!),
            child: ClipOval(child: child),
          ),
          child: Builder(
            builder: (context) => ColoredBox(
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
          ),
        ),
        Positioned(
          left: Tema.margine, top: 0, bottom: 0, width: 800,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('Sto preparando', style: Tema.grande),
            const SizedBox(height: 10),
            Titolo(game.title, larghezza: 760, corpo: 112),
            const SizedBox(height: 32),
            Text('Il gioco si apre da solo appena è pronto.', style: Tema.grande),
          ]),
        ),
      ]),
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
