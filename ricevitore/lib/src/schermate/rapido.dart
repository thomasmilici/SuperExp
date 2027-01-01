import 'package:flutter/widgets.dart';

import '../android.dart';
import '../aspetto/componenti.dart';
import '../aspetto/scelte.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../modello.dart';
import '../stato.dart';
import 'avanzate.dart';
import 'comuni.dart';
import 'libreria.dart';
import 'menu.dart';
import 'moonlight.dart';
import 'ritorno.dart';

/// Lo stato di tutto in un colpo d'occhio, sopra la schermata in cui si è.
class QuickPanel extends StatefulWidget {
  const QuickPanel({super.key});
  @override
  State<QuickPanel> createState() => _QuickPanelState();
}

class _QuickPanelState extends State<QuickPanel> {
  static const _days = ['lunedì', 'martedì', 'mercoledì', 'giovedì', 'venerdì', 'sabato', 'domenica'];

  /// Con un gioco aperto la sospensione va confermata.
  bool _sure = false;

  void _sleep(AppState state) {
    if (state.running != null && !_sure) return setState(() => _sure = true);
    state.sleepPc();
    back(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final fondo = Tinte.neutre.fondo;
    final connected = state.link == Link.connected;
    final running = state.games.where((g) => g.id == state.running).firstOrNull;
    final week = state.playTime.week(DateTime.now()), total = week.fold(0, (a, b) => a + b);
    final most = week.indexed.reduce((a, b) => b.$2 > a.$2 ? b : a).$1;
    final streaming = state.streaming, moonlight = state.moonlight;
    const gap = SizedBox(width: 20, height: 20);

    return PadScreen(
      on: {Pad.b: () => back(context), Pad.quick: () => back(context)},
      hints: const [('A', 'Apri'), ('B', 'Chiudi')],
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [fondo.withValues(alpha: .74), fondo.withValues(alpha: .74), fondo, fondo], stops: const [0, .8, .92, 1]),
        ),
        child: Align(
          alignment: Alignment.centerRight,
          child: Container(
            width: 800,
            height: double.infinity,
            color: fondo,
            padding: const EdgeInsets.fromLTRB(56, 76, 72, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Pannello rapido', style: Tema.titolo(50, larghezza: 104)),
              const SizedBox(height: 44),
              Row(children: [
                Expanded(
                  child: Cella(
                    'PC da gioco',
                    value: !connected ? 'Non risponde' : running != null ? 'In gioco' : 'Pronto',
                    note: connected && running != null ? running.title : state.pcName,
                    autofocus: true,
                    onPressed: () => running != null ? open(context, ReturnScreen(running)) : state.refresh(),
                  ),
                ),
                gap,
                Expanded(
                  child: Cella(
                    'Libreria',
                    value: state.games.length == 1 ? '1 gioco' : '${state.games.length} giochi',
                    note: connected ? 'Aggiornata adesso' : 'Salvata qui',
                    onPressed: () => open(context, const LibraryScreen()),
                  ),
                ),
              ]),
              gap,
              Cella(
                'Questa settimana',
                value: total == 0 ? 'Niente ancora' : playedFor(total),
                note: total == 0 ? 'Il tempo giocato da qui' : 'Più di tutto ${_days[most]}',
                figura: Settimana(week),
              ),
              gap,
              if (moonlight is MoonlightAndroid)
                Row(children: [
                  Expanded(child: Cella('Moonlight', value: 'Qualità', note: 'E preparazione', onPressed: () => openMoonlight(context, moonlight))),
                  gap,
                  Expanded(
                    child: Cella(
                      'Rete',
                      value: state.network.measured ? state.network.verdict.title : 'Da provare',
                      note: state.network.measured ? 'Fino a ${state.network.mbps} Mbps' : 'E altre regolazioni',
                      onPressed: () => open(context, const AdvancedScreen()),
                    ),
                  ),
                ])
              else
                Row(children: [
                  Expanded(
                    child: Cella(
                      'Qualità',
                      value: streaming.on(screen(), state.network).label,
                      note: streaming.changed ? 'Scelta a mano' : 'Profilo ${streaming.quality.label}',
                      onPressed: () => open(context, const QualityScreen()),
                    ),
                  ),
                  gap,
                  Expanded(
                    child: Cella(
                      'HDR',
                      value: streaming.hdr ? 'Acceso' : 'Spento',
                      note: 'Dal prossimo gioco',
                      onPressed: () => state.setStreaming(streaming.copyWith(hdr: !streaming.hdr)),
                    ),
                  ),
                ]),
              const SizedBox(height: 28),
              if (connected)
                Pulsante(_sure && running != null ? 'Un gioco è aperto: sospendi lo stesso' : 'Sospendi il PC', onPressed: () => _sleep(state))
              else
                Pulsante('Cerca il PC', onPressed: state.refresh),
              const SizedBox(height: 14),
              Text(connected ? 'Poi si risveglia dal PC.' : 'Se è sospeso, risveglialo dal PC.', style: Tema.tenue.copyWith(fontSize: 25)),
            ]),
          ),
        ),
      ),
    );
  }
}
