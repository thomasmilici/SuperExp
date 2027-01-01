import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import '../stato.dart';
import '../streaming.dart';
import 'avanzate.dart';
import 'cerca.dart';
import 'comuni.dart';
import 'launcher.dart';
import 'libreria.dart';

/// Pannello laterale: la schermata sotto resta visibile, scurita.
class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final fondo = Tinte.neutre.fondo;
    return PadScreen(
      on: {Pad.b: () => back(context), Pad.menu: () => back(context)},
      menuLabel: 'Chiudi menu',
      hints: const [('A', 'Scegli'), ('B', 'Indietro')],
      child: DecoratedBox(
        // In basso il velo è pieno, così i comandi della schermata sotto non si confondono con questi.
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [fondo.withValues(alpha: .74), fondo.withValues(alpha: .74), fondo, fondo], stops: const [0, .8, .92, 1]),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: 720,
            height: double.infinity,
            color: fondo,
            padding: const EdgeInsets.fromLTRB(60, 44, 60, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.only(left: 36),
                child: Row(children: [
                  Marchio(acceso: state.link == Link.connected),
                  const SizedBox(width: 14),
                  Text('SuperExp', style: Tema.base.copyWith(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -1)),
                ]),
              ),
              const SizedBox(height: 56),
              Voce('Libreria', note: state.games.length == 1 ? '1 gioco' : '${state.games.length} giochi', autofocus: true, onPressed: () => open(context, const LibraryScreen())),
              const SizedBox(height: 10),
              Voce('Cerca', onPressed: () => open(context, const SearchScreen())),
              const SizedBox(height: 10),
              Voce('Qualità dello streaming', note: state.quality.label, onPressed: () => open(context, const QualityScreen())),
              const SizedBox(height: 10),
              Voce('Installa giochi', note: 'Dai negozi del tuo PC', onPressed: () => open(context, const LaunchersScreen())),
              const SizedBox(height: 10),
              Voce('Aggiorna la libreria', note: state.link == Link.connected ? 'Collegato a ${state.pcName}' : '${state.pcName} non risponde', onPressed: state.refresh),
              const SizedBox(height: 10),
              if (state.update != null) ...[
                Voce(state.updating ? 'Aggiornamento in corso' : 'Aggiorna SuperExp', note: 'Versione ${state.update}', onPressed: state.installNow),
                const SizedBox(height: 10),
              ],
              const Voce('Esci da SuperExp', onPressed: SystemNavigator.pop),
            ]),
          ),
        ),
      ),
    );
  }
}

class QualityScreen extends StatelessWidget {
  const QualityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context), fitta = Tema.fitto(context);
    Widget carta(Quality q) => Expanded(
          child: Carta(
            title: q.label, text: q.description, selected: q == state.quality,
            figura: (context, colore) => _Figura(q, colore, state.featured),
            onPressed: () => state.chooseQuality(q),
          ),
        );
    Widget fila(List<Quality> scelte) => Row(children: [
          for (final q in scelte) ...[if (q != scelte.first) const SizedBox(width: 28), carta(q)],
        ]);
    return PadScreen(
      on: {Pad.b: () => back(context)},
      hints: const [('A', 'Usa'), ('B', 'Indietro')],
      child: Stanza(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Tema.margine, 0, Tema.margine, 84),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Titolo('Qualità dello streaming', larghezza: fitta ? 860 : 1240, corpo: fitta ? 66 : 84),
                const SizedBox(height: 18),
                Text('Vale su questo schermo, dal prossimo gioco che avvii.', style: Tema.base.copyWith(fontSize: 30)),
                SizedBox(height: fitta ? 32 : 40),
                if (Tema.stretto(context)) ...[
                  fila(Quality.values.sublist(0, 2)),
                  const SizedBox(height: 28),
                  fila(Quality.values.sublist(2)),
                ] else
                  fila(Quality.values),
                SizedBox(height: fitta ? 32 : 40),
                Row(children: [
                  Pulsante('Avanzate', onPressed: () => open(context, const AdvancedScreen())),
                  const SizedBox(width: 36),
                  Expanded(child: Text('${state.streaming.changed ? 'Con le tue modifiche. ' : ''}${planLine(state)}', maxLines: 2, overflow: TextOverflow.ellipsis, style: Tema.base)),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Quanto è grande l'immagine rispetto al 4K e quanto è fitta nel tempo.
class _Figura extends StatelessWidget {
  const _Figura(this.quality, this.colore, this.game);
  final Quality quality;
  final Color colore;
  final Game? game;

  @override
  Widget build(BuildContext context) {
    final (double parte, int tacche) = switch (quality) {
      Quality.auto => (1, 60),
      Quality.fast => (.5, 60),
      Quality.balanced => (2 / 3, 30),
      Quality.best => (1, 30),
    };
    final foto = StateScope.of(context).image(game?.hero);
    return Column(children: [
      AspectRatio(
        aspectRatio: 16 / 9,
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: colore, width: 2)),
          child: Align(
            alignment: Alignment.bottomLeft,
            child: FractionallySizedBox(
              widthFactor: parte, heightFactor: parte,
              child: Opacity(
                // Automatica cambia da schermo a schermo: si vede in trasparenza.
                opacity: quality == Quality.auto ? .55 : 1,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: foto == null
                      ? DecoratedBox(decoration: BoxDecoration(color: Stanza.of(context).luce))
                      : Image.file(foto, fit: BoxFit.cover, alignment: const Alignment(.42, 0), cacheWidth: 960, filterQuality: FilterQuality.medium),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 18),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var i = 0; i < tacche; i++) Container(width: 3, height: 22, decoration: BoxDecoration(color: colore.withValues(alpha: .75), borderRadius: BorderRadius.circular(2))),
      ]),
    ]);
  }
}
