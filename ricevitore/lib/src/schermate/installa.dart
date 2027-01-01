import 'dart:io';

import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import 'comuni.dart';

/// Manca Moonlight: SuperExp lo installa da qui, senza uscire.
class InstallScreen extends StatelessWidget {
  const InstallScreen(this.problem, {super.key});
  final String problem;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final busy = state.installing;
    return PadScreen(
      on: {if (!busy) Pad.b: state.clearProblem},
      hints: busy ? const [] : const [('A', 'Scegli'), ('B', 'Non ora')],
      child: Stanza(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Titolo(busy ? 'Installo Moonlight' : 'Manca Moonlight', larghezza: 1100),
                const SizedBox(height: 32),
                SizedBox(width: 1000, child: Text(busy ? _waiting : problem, style: Tema.grande)),
                const SizedBox(height: 56),
                SizedBox(
                  height: 84,
                  child: busy
                      ? null
                      : Row(children: [
                          Pulsante('Installa Moonlight', autofocus: true, onPressed: state.installStreaming),
                          const SizedBox(width: 26),
                          Pulsante('Non ora', onPressed: state.clearProblem),
                        ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  static final _waiting = Platform.isWindows
      ? 'Ci vuole qualche minuto. Windows chiederà il permesso: per rispondere Sì servono il mouse o la tastiera.'
      : 'Ci vuole qualche minuto. Quando è pronto si torna da soli dov’eri.';
}
