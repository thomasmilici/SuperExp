import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../stato.dart';
import '../streaming.dart';
import 'comuni.dart';
import 'libreria.dart';

class MenuScreen extends StatelessWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    return _Elenco(title: 'Menu', closeWithMenu: true, children: [
      Voce('Libreria', note: '${state.games.length} giochi', autofocus: true, onPressed: () => open(context, const LibraryScreen())),
      Voce('Qualità dello streaming', note: state.quality.label, onPressed: () => open(context, const QualityScreen())),
      Voce('Aggiorna la libreria', note: state.link == Link.connected ? 'Collegato a ${state.pcName}' : '${state.pcName} non risponde', onPressed: state.refresh),
      if (state.update != null)
        Voce(state.updating ? 'Aggiornamento in corso' : 'Aggiorna SuperExp', note: 'Versione ${state.update}', onPressed: state.installNow),
      Voce('Esci da SuperExp', onPressed: SystemNavigator.pop),
    ]);
  }
}

class QualityScreen extends StatelessWidget {
  const QualityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    return _Elenco(title: 'Qualità dello streaming', children: [
      for (final q in Quality.values)
        Voce(q.label, note: q.description, selected: q == state.quality, autofocus: q == state.quality, onPressed: () => state.chooseQuality(q)),
    ]);
  }
}

class _Elenco extends StatelessWidget {
  const _Elenco({required this.title, required this.children, this.closeWithMenu = false});
  final String title;
  final List<Widget> children;
  final bool closeWithMenu;

  @override
  Widget build(BuildContext context) => PadScreen(
        on: {Pad.b: () => back(context), if (closeWithMenu) Pad.menu: () => back(context)},
        menuLabel: 'Chiudi menu',
        hints: const [('A', 'Scegli'), ('B', 'Indietro')],
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Padding(padding: const EdgeInsets.fromLTRB(Tema.margine, 0, Tema.margine, 24), child: Text(title, style: Tema.titolo)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(Tema.margine, 11, Tema.margine, 40),
              children: [
                for (final child in children)
                  Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(bottom: 24), child: SizedBox(width: 900, child: child))),
              ],
            ),
          ),
        ]),
      );
}
