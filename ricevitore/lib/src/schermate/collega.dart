import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../stato.dart';
import 'comuni.dart';

/// Primo avvio: trova il PC e mostra il codice da confrontare.
class ConnectScreen extends StatelessWidget {
  const ConnectScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    final (title, text) = switch (state.link) {
      Link.confirming => ('Conferma sul PC', 'Controlla che sul PC ci sia lo stesso numero, poi scegli Conferma.'),
      Link.notFound => ('Non trovo il PC', state.problem ?? 'Accendi il PC, apri SuperExp e scegli "Aggiungi un dispositivo".'),
      _ => ('Cerco il PC', 'Sul PC apri SuperExp e scegli "Aggiungi un dispositivo".'),
    };
    final code = state.code;
    return PadScreen(
      hints: state.link == Link.notFound ? const [('A', 'Scegli')] : const [],
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          const Marchio(size: 96),
          const SizedBox(height: 32),
          Text(title, style: Tema.titolone),
          const SizedBox(height: 16),
          SizedBox(width: 1100, child: Text(text, style: Tema.tenue.copyWith(fontSize: 30))),
          const SizedBox(height: 48),
          if (code != null)
            Text('${code.substring(0, 3)} ${code.substring(3)}', style: Tema.numeri.copyWith(fontSize: 120, height: 1.1, letterSpacing: 6))
          else if (state.link == Link.notFound)
            Row(children: [
              Pulsante('Riprova', primary: true, autofocus: true, onPressed: state.search),
              const SizedBox(width: 28),
              Pulsante('Esci', onPressed: SystemNavigator.pop),
            ])
          else
            const SizedBox(height: 76),
        ]),
      ),
    );
  }
}
