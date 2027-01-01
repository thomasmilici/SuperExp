import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/scelte.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../stato.dart';
import 'comuni.dart';

/// Misura la rete tra il PC e questo dispositivo e dice che cosa ne farà SuperExp.
class NetworkScreen extends StatefulWidget {
  const NetworkScreen({super.key});
  @override
  State<NetworkScreen> createState() => _NetworkScreenState();
}

class _NetworkScreenState extends State<NetworkScreen> {
  late final AppState _state;

  @override
  void initState() {
    super.initState();
    _state = StateScope.read(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _state.measure() : null);
  }

  @override
  void dispose() {
    _state.stopMeasuring();
    super.dispose();
  }

  static String _number(double v) => (v < 10 ? v.toStringAsFixed(1) : '${v.round()}').replaceAll('.0', '').replaceAll('.', ',');

  /// Che cosa cambia nelle prossime partite.
  static String _effect(AppState state) {
    final network = state.network;
    if (!state.streaming.adapt) return '"Adatta alla rete" è spenta: resta tutto come l’hai scelto.';
    final ready = state.tuningProblem == null;
    if (!ready && !state.moonlight.takesOptions) return 'Per adattare lo streaming serve il PC. ${state.tuningProblem}';
    final limit = (network.limit! / 1000).round();
    return 'SuperExp userà al massimo $limit Mbps${network.guard > 0 && ready ? ' e più protezione dalle perdite' : ''}. Il resto è di riserva.';
  }

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context), network = state.network, measuring = state.measuring, problem = state.measureProblem;
    final done = measuring == null && problem == null && network.measured;
    final celle = [
      Cella('Velocità', value: network.mbps >= 200 ? '200 Mbps o più' : '${network.mbps} Mbps', note: 'Senza perdere dati'),
      Cella('Dati persi', value: '${_number(network.loss)}%', note: network.loss < .1 ? 'Nessun problema' : 'A questa velocità'),
      Cella('Ritardo', value: '${_number(network.delay)} ms', note: 'Andata e ritorno'),
      Cella('Oscillazione', value: '${_number(network.jitter)} ms', note: 'Meno è, meglio è'),
    ];
    final perRiga = Tema.stretto(context) ? 2 : 4;
    return PadScreen(
      on: {Pad.b: () => back(context)},
      hints: const [('A', 'Scegli'), ('B', 'Indietro')],
      child: Stanza(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Tema.margine, 0, Tema.margine, 84),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Titolo(done ? network.verdict.title : problem != null ? 'Prova non riuscita' : 'Provo la rete', larghezza: 840, corpo: 92),
                const SizedBox(height: 20),
                Text(
                  done ? network.verdict.advice : problem ?? 'Il PC manda dati sempre più in fretta, come durante una partita. Bastano circa dieci secondi.',
                  style: Tema.grande,
                ),
                const SizedBox(height: 40),
                if (done) ...[
                  for (var i = 0; i < celle.length; i += perRiga)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: Row(children: [
                        for (final (j, c) in celle.skip(i).take(perRiga).indexed) ...[if (j > 0) const SizedBox(width: 20), Expanded(child: c)],
                      ]),
                    ),
                  const SizedBox(height: 12),
                  Text(_effect(state), style: Tema.base.copyWith(fontSize: 28)),
                  const SizedBox(height: 36),
                ] else if (measuring != null) ...[
                  Row(children: [
                    Avanzamento(measuring.$1, width: 560),
                    const SizedBox(width: 28),
                    Text(measuring.$2 == 0 ? 'Misuro il ritardo' : '${measuring.$2} Mbps', style: Tema.base),
                  ]),
                  const SizedBox(height: 48),
                ],
                Row(key: ValueKey(measuring == null), children: [
                  Pulsante(done ? 'Fatto' : measuring != null ? 'Annulla' : 'Indietro', autofocus: true, onPressed: () => back(context)),
                  if (measuring == null) ...[const SizedBox(width: 26), Pulsante(done ? 'Ripeti' : 'Riprova', onPressed: state.measure)],
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
