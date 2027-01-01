import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/scelte.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../rete.dart';
import '../stato.dart';
import '../streaming.dart';
import 'comuni.dart';
import 'rete.dart';

/// Una regolazione: che cosa cambia e quando conviene, con parole di tutti i giorni.
class _Riga {
  const _Riga(this.label, this.note, this.values, this.index, this.change, {this.onPc = false});
  final String label, note;
  final List<String> values;
  final int index;
  final StreamSettings Function(int i) change;

  /// La applica Apollo sul PC. Le altre le applica Moonlight qui.
  final bool onPc;
}

/// Ogni scelta si salva subito. Quello che si chiede davvero sta scritto in fondo.
class AdvancedScreen extends StatefulWidget {
  const AdvancedScreen({super.key});
  @override
  State<AdvancedScreen> createState() => _AdvancedScreenState();
}

class _AdvancedScreenState extends State<AdvancedScreen> {
  int _tab = 0;

  /// Riga scelta, di cui si legge la spiegazione. Oltre l'ultima c'è la prova della rete.
  int _row = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? StateScope.read(context).askTuning() : null);
  }

  Map<String, List<_Riga>> _tabs(AppState state) {
    final s = state.streaming, profile = StreamSettings(quality: s.quality).on(screen());
    _Riga numbers(String label, String note, List<int> values, int value, String Function(int) write, String automatic, StreamSettings Function(int) change, {bool onPc = false}) =>
        _Riga(label, note, [for (final v in values) v == 0 ? automatic : write(v)], values.indexOf(value), (i) => change(values[i]), onPc: onPc);
    _Riga toggle(String label, String note, String off, String on, bool value, StreamSettings Function(bool) change) =>
        _Riga(label, note, [off, on], value ? 1 : 0, (i) => change(i == 1));
    final takesOptions = state.moonlight.takesOptions;
    final tabs = {
      'Immagine': [
        numbers('Risoluzione', 'Più alta è più nitida, ma chiede più banda e più lavoro a tutti e due i dispositivi.', StreamSettings.heights, s.height, heightLabel, 'Dal profilo, ${heightLabel(profile.height)}', (v) => s.copyWith(height: v)),
        numbers('Fotogrammi al secondo', 'Più sono, più il movimento è fluido e la risposta ai comandi rapida.', StreamSettings.rates, s.fps, (v) => '$v', 'Dal profilo, ${profile.fps}', (v) => s.copyWith(fps: v)),
        _Riga('Formato video', 'HEVC e AV1 danno un’immagine migliore a parità di banda. H.264 funziona ovunque.', [for (final c in VideoCodec.values) c.label], s.codec.index, (i) => s.copyWith(codec: VideoCodec.values[i])),
        toggle('HDR', 'Luci più forti e più sfumature. Servono uno schermo HDR e HDR acceso in Windows.', 'Spento', 'Acceso', s.hdr, (v) => s.copyWith(hdr: v)),
        toggle('Colori pieni (4:4:4)', 'Scritte e dettagli colorati più netti. Raddoppia la banda e non tutte le schede video ci riescono.', 'Spenti', 'Accesi', s.fullColor, (v) => s.copyWith(fullColor: v)),
      ],
      'Rete': [
        toggle('Adatta alla rete', 'SuperExp misura la rete, impara da ogni partita e abbassa la banda quando i dati si perdono.', 'No', 'Sì', s.adapt, (v) => s.copyWith(adapt: v)),
        numbers('Banda massima', 'Più banda, immagine più pulita. Se l’immagine si blocca o si sgrana a quadretti, abbassala.', StreamSettings.bands, s.mbps, (v) => '$v Mbps', 'Automatica', (v) => s.copyWith(mbps: v), onPc: !takesOptions),
        _Riga('Protezione dalle perdite', 'Dati di riserva per ricostruire quelli persi. Con il Wi-Fi disturbato aiuta, ma toglie banda all’immagine.', [for (final p in Protection.values) p.label], s.protection.index, (i) => s.copyWith(protection: Protection.values[i]), onPc: true),
        toggle('Dimensione dei pacchetti', 'Piccoli aiutano con VPN, powerline e reti che si bloccano appena parte il gioco.', 'Automatica', 'Piccoli', s.smallPackets, (v) => s.copyWith(smallPackets: v)),
      ],
      'Fluidità': [
        toggle('Immagine senza strappi', 'Aspetta che lo schermo sia pronto. Spegnila per il minimo ritardo, se accetti qualche linea spezzata.', 'No', 'Sì', s.vsync, (v) => s.copyWith(vsync: v)),
        toggle('Ritmo regolare', 'Toglie i piccoli scatti e aggiunge un filo di ritardo. Funziona con "Immagine senza strappi".', 'No', 'Sì', s.pacing, (v) => s.copyWith(pacing: v)),
        _Riga('Decodifica', 'Chi apre le immagini qui. La scheda video è più veloce; il processore serve se l’immagine è rovinata.', [for (final d in VideoDecoder.values) d.label], s.decoder.index, (i) => s.copyWith(decoder: VideoDecoder.values[i])),
        _Riga('Codifica sul PC', 'Accurata migliora l’immagine quando la banda è poca; Veloce lascia più respiro al gioco.', [for (final e in Encoder.values) e.label], s.encoder.index, (i) => s.copyWith(encoder: Encoder.values[i]), onPc: true),
      ],
      'Suono e comandi': [
        _Riga('Audio', 'Scegli 5.1 o 7.1 solo se hai casse o una soundbar che lo ricevono.', [for (final a in AudioLayout.values) a.label], s.audio.index, (i) => s.copyWith(audio: AudioLayout.values[i])),
        toggle('Suona anche sul PC', 'Il gioco si sente qui e anche dalle casse del PC.', 'No', 'Sì', s.audioOnPc, (v) => s.copyWith(audioOnPc: v)),
        toggle('Scambia A con B e X con Y', 'Per i controller che hanno queste lettere in un altro ordine.', 'No', 'Sì', s.swapButtons, (v) => s.copyWith(swapButtons: v)),
        toggle('Mostra le prestazioni nel gioco', 'Fotogrammi, ritardo e dati persi, scritti sopra il gioco.', 'No', 'Sì', s.stats, (v) => s.copyWith(stats: v)),
      ],
    };
    if (takesOptions) return tabs;
    // Moonlight qui si regola da sé: restano le scelte che fa rispettare il PC.
    return {
      for (final MapEntry(:key, :value) in tabs.entries)
        if (value.where((r) => r.onPc || r.label == 'Adatta alla rete').toList() case final rows when rows.isNotEmpty) key: rows,
    };
  }

  /// Che cosa si sa già della rete.
  static String _known(Network network) => [
        if (network.measured) '${network.verdict.title}, fino a ${network.mbps} Mbps.',
        if (network.last case final last?) 'Nell’ultima partita ${last.loss < .1 ? 'non si è perso nulla' : 'si è perso il ${percent(last.loss)}'}.',
      ].join(' ');

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context), tabs = _tabs(state), labels = tabs.keys.toList(), rows = tabs[labels[_tab]]!;
    final network = labels[_tab] == 'Rete', row = _row < rows.length ? rows[_row] : null;
    void show(int tab) => setState(() {
          _tab = tab % labels.length;
          _row = 0;
        });
    final note = row == null
        ? 'Misura velocità, perdite e ritardo tra il PC e questo dispositivo.'
        : row.onPc && state.tuningProblem != null ? 'Non ancora attiva. ${state.tuningProblem}' : row.note;

    return PadScreen(
      on: {
        Pad.b: () => back(context),
        Pad.x: () => state.setStreaming(StreamSettings(quality: state.streaming.quality)),
        Pad.left: () => show(_tab - 1),
        Pad.right: () => show(_tab + 1),
      },
      hints: const [(Tasto.lati, 'Cambia'), ('X', 'Ripristina tutto'), ('B', 'Salva ed esci')],
      child: Stanza(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Tema.margine, 0, Tema.margine, 84),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Titolo(state.moonlight.takesOptions ? 'Qualità avanzata' : 'Regolazioni', larghezza: 760, corpo: 58),
                const SizedBox(height: 20 - Schede.spazio),
                Schede(labels: labels, active: _tab, onChanged: show),
                const SizedBox(height: 22 - Schede.spazio),
                // Lo spazio resta quello della scheda più piena, così passando da una all'altra non salta nulla.
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 5 * 86 + 4 * 10),
                  child: Column(
                    key: ValueKey(_tab),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (i, r) in rows.indexed) ...[
                        if (i > 0) const SizedBox(height: 10),
                        Regolazione(
                          r.label, values: r.values, index: r.index, autofocus: i == 0,
                          onSelected: () => setState(() => _row = i),
                          onChanged: (v) => state.setStreaming(r.change(v)),
                        ),
                      ],
                      if (network) ...[
                        const SizedBox(height: 10),
                        Row(children: [
                          Pulsante('Prova la rete', onSelected: () => setState(() => _row = rows.length), onPressed: () => open(context, const NetworkScreen())),
                          const SizedBox(width: 28),
                          Expanded(child: Text(_known(state.network), maxLines: 2, overflow: TextOverflow.ellipsis, style: Tema.tenue.copyWith(height: 1.3))),
                        ]),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(height: 74, child: Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: Tema.base.copyWith(fontSize: 26, height: 1.4))),
                    const SizedBox(height: 8),
                    Text(planLine(state), style: Tema.tenue),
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
