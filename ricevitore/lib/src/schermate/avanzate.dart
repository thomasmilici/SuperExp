import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/scelte.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../streaming.dart';
import 'comuni.dart';

/// Ogni scelta si salva subito. Quello che si chiede davvero sta scritto in fondo.
class AdvancedScreen extends StatelessWidget {
  const AdvancedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context), s = state.streaming;
    final profile = StreamSettings(quality: s.quality).on(screen());
    Regolazione numbers(String label, List<int> values, int value, String Function(int) write, String automatic, StreamSettings Function(int) change, {bool autofocus = false}) => Regolazione(
          label,
          values: [for (final v in values) v == 0 ? automatic : write(v)],
          index: values.indexOf(value),
          autofocus: autofocus,
          onChanged: (i) => state.setStreaming(change(values[i])),
        );
    Regolazione toggle(String label, String off, String on, bool value, StreamSettings Function(bool) change) =>
        Regolazione(label, values: [off, on], index: value ? 1 : 0, onChanged: (i) => state.setStreaming(change(i == 1)));
    final rows = [
      numbers('Risoluzione', StreamSettings.heights, s.height, heightLabel, 'Dal profilo, ${heightLabel(profile.height)}', (v) => s.copyWith(height: v), autofocus: true),
      numbers('Fotogrammi al secondo', StreamSettings.rates, s.fps, (v) => '$v', 'Dal profilo, ${profile.fps}', (v) => s.copyWith(fps: v)),
      numbers('Banda massima', StreamSettings.bands, s.mbps, (v) => '$v Mbps', 'Automatica', (v) => s.copyWith(mbps: v)),
      Regolazione('Formato video', values: [for (final c in VideoCodec.values) c.label], index: s.codec.index, onChanged: (i) => state.setStreaming(s.copyWith(codec: VideoCodec.values[i]))),
      toggle('HDR', 'Spento', 'Acceso', s.hdr, (v) => s.copyWith(hdr: v)),
      Regolazione('Audio', values: [for (final a in AudioLayout.values) a.label], index: s.audio.index, onChanged: (i) => state.setStreaming(s.copyWith(audio: AudioLayout.values[i]))),
      toggle('Mostra le prestazioni nel gioco', 'No', 'Sì', s.stats, (v) => s.copyWith(stats: v)),
    ];
    return PadScreen(
      on: {
        Pad.b: () => back(context),
        Pad.x: () => state.setStreaming(StreamSettings(quality: s.quality)),
      },
      hints: const [(Tasto.lati, 'Cambia'), ('X', 'Ripristina'), ('B', 'Salva ed esci')],
      child: Stanza(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Tema.margine, 0, Tema.margine, 84),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                const Titolo('Qualità avanzata', larghezza: 1240, corpo: 76),
                const SizedBox(height: 30),
                for (final (i, row) in rows.indexed) ...[if (i > 0) const SizedBox(height: 10), row],
                const SizedBox(height: 22),
                Padding(padding: const EdgeInsets.only(left: 40), child: Text(planLine(s), style: Tema.base)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
