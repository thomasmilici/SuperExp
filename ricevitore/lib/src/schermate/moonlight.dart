import 'package:flutter/widgets.dart';

import '../android.dart';
import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import 'comuni.dart';

Future<void> openMoonlight(BuildContext context, MoonlightAndroid moonlight) =>
    open(context, Builder(builder: (context) => MoonlightScreen(moonlight, onClose: () => back(context))));

/// Su Android lo streaming passa da Moonlight, che va installato e abbinato una volta sola.
class MoonlightScreen extends StatefulWidget {
  const MoonlightScreen(this.moonlight, {super.key, required this.onClose, this.problem});
  final MoonlightAndroid moonlight;
  final VoidCallback onClose;

  /// Perché si è finiti qui, se il gioco non è partito.
  final String? problem;

  @override
  State<MoonlightScreen> createState() => _MoonlightScreenState();
}

class _MoonlightScreenState extends State<MoonlightScreen> {
  bool? _installed;
  bool _loading = false;
  late final AppLifecycleListener _return;

  @override
  void initState() {
    super.initState();
    // Si torna qui dal negozio o da Moonlight: nel frattempo può essere cambiato tutto.
    _return = AppLifecycleListener(onResume: _look);
    _look();
  }

  @override
  void dispose() {
    _return.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final installed = await widget.moonlight.installed();
    if (mounted) setState(() => _installed = installed);
  }

  Future<void> _install() async {
    if (_loading) return;
    setState(() => _loading = true);
    await widget.moonlight.install();
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final installed = _installed;
    if (installed == null) return const Stanza(child: SizedBox.expand());
    return PadScreen(
      on: {Pad.b: widget.onClose},
      hints: const [('A', 'Scegli'), ('B', 'Indietro')],
      child: Stanza(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const StatusBar(),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Tema.margine, 0, Tema.margine, 100),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Titolo(installed ? 'Moonlight' : 'Manca Moonlight', larghezza: 1000, corpo: 112),
                const SizedBox(height: 18),
                Text(widget.problem ?? 'È l’app che porta il gioco su questo schermo. Si prepara una volta sola.', style: Tema.grande),
                const SizedBox(height: 40),
                _Passo(1, 'Installa Moonlight. È gratis e lo scarica SuperExp: Android chiede solo di confermare.', fatto: installed),
                const _Passo(2, 'Aprilo e scegli il tuo PC. Il numero che compare va scritto sul PC, nella pagina PIN di Apollo.'),
                const _Passo(3, 'Scegli di nuovo il PC: quando tra le voci vedi SuperExp è tutto pronto. Torna qui e gioca.'),
                const SizedBox(height: 14),
                Text('Anche risoluzione, immagini al secondo e banda si scelgono nelle impostazioni di Moonlight.', style: Tema.tenue),
                const SizedBox(height: 44),
                Row(children: [
                  Pulsante(
                    installed ? 'Apri Moonlight' : _loading ? 'Scarico Moonlight…' : 'Installa Moonlight',
                    key: ValueKey(installed), autofocus: true,
                    onPressed: installed ? widget.moonlight.open : _install,
                  ),
                  const SizedBox(width: 26),
                  Pulsante('Indietro', onPressed: widget.onClose),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Passo extends StatelessWidget {
  const _Passo(this.numero, this.testo, {this.fatto = false});
  final int numero;
  final String testo;
  final bool fatto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 60,
            child: fatto
                ? const Align(alignment: Alignment.centerLeft, heightFactor: 1, child: Padding(padding: EdgeInsets.only(top: 8), child: Spunta(size: 34)))
                : Text('$numero', style: Tema.titolo(40, larghezza: 88, peso: 700, colore: Stanza.of(context).luce).copyWith(height: 1.15)),
          ),
          Expanded(child: Text(testo, style: Tema.grande)),
        ]),
      );
}
