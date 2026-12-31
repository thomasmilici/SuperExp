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
    final code = state.code;
    return PadScreen(
      hints: state.link == Link.notFound ? const [('A', 'Scegli')] : const [],
      child: Stanza(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
          child: state.link == Link.confirming && code != null ? _Code(code) : _Search(found: state.link != Link.notFound, problem: state.problem),
        ),
      ),
    );
  }
}

class _Code extends StatelessWidget {
  const _Code(this.code);
  final String code;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('Sul PC vedi lo stesso numero?', style: Tema.base.copyWith(fontSize: 40, fontWeight: FontWeight.w700)),
        const SizedBox(height: 40),
        Titolo('${code.substring(0, 3)} ${code.substring(3)}', larghezza: 1660, corpo: 290, colore: Stanza.of(context).luce),
        const SizedBox(height: 48),
        SizedBox(
          width: 1000,
          child: Text('Se è uguale, sul PC scegli Conferma e questo schermo si collega da solo. Se è diverso, rifiuta: qualcun altro potrebbe essersi messo in mezzo.', style: Tema.grande),
        ),
      ]);
}

class _Search extends StatelessWidget {
  const _Search({required this.found, this.problem});
  final bool found;
  final String? problem;

  @override
  Widget build(BuildContext context) {
    final state = StateScope.of(context);
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Titolo(found ? 'Cerco il PC' : 'Non trovo il PC', larghezza: 860),
          const SizedBox(height: 32),
          SizedBox(
            width: 860,
            child: Text(
              found ? 'Sul PC apri SuperExp e scegli "Aggiungi un dispositivo".' : problem ?? 'Accendi il PC, apri SuperExp e scegli "Aggiungi un dispositivo".',
              style: Tema.grande,
            ),
          ),
          const SizedBox(height: 56),
          SizedBox(
            height: 84,
            child: found
                ? null
                : Row(children: [
                    Pulsante('Riprova', autofocus: true, onPressed: state.search),
                    const SizedBox(width: 26),
                    const Pulsante('Esci', onPressed: SystemNavigator.pop),
                  ]),
          ),
        ]),
      ),
      _Sign(searching: found),
    ]);
  }
}

/// Il marchio in grande: il punto pulsa mentre si cerca il PC e resta spento se non si trova.
class _Sign extends StatefulWidget {
  const _Sign({required this.searching});
  final bool searching;
  @override
  State<_Sign> createState() => _SignState();
}

class _SignState extends State<_Sign> with SingleTickerProviderStateMixin {
  static const _lato = 620.0;
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(_Sign old) {
    super.didUpdateWidget(old);
    _update();
  }

  void _update() {
    if (!widget.searching || MediaQuery.disableAnimationsOf(context)) {
      _pulse
        ..stop()
        ..value = 0;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: _lato,
        child: Stack(clipBehavior: Clip.none, children: [
          Marchio(size: _lato, acceso: widget.searching),
          if (widget.searching)
            Positioned(
              left: _lato * 203 / 240 - 170, top: _lato * 36 / 240 - 170,
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (_, _) => CustomPaint(
                  size: const Size.square(340),
                  painter: PuntoAcceso(Tinte.neutre.luce, raggio: _lato * 21 / 240, alone: .35 + .65 * Curves.easeInOut.transform(_pulse.value)),
                ),
              ),
            ),
        ]),
      );
}
