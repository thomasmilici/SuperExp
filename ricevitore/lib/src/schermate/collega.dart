import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../aggiornamenti.dart';
import '../aspetto/componenti.dart';
import '../aspetto/tema.dart';
import '../comandi.dart';
import '../stato.dart';
import 'comuni.dart';
import 'indirizzo.dart';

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
    final narrow = Tema.stretto(context);
    final sign = _Sign(searching: found, size: narrow ? 380 : 620);
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          if (narrow) ...[sign, const SizedBox(height: 48)],
          Titolo(found ? 'Cerco il PC' : state.answered ? 'PC trovato' : 'Non trovo il PC', larghezza: 860),
          const SizedBox(height: 32),
          SizedBox(
            width: 860,
            child: Text(
              found ? 'Sul PC apri SuperExp e scegli "Aggiungi un dispositivo". La ricerca può durare mezzo minuto.' : problem ?? 'Accendi il PC, apri SuperExp e scegli "Aggiungi un dispositivo".',
              style: Tema.grande,
            ),
          ),
          const SizedBox(height: 56),
          if (found)
            const SizedBox(height: 84)
          else
            Wrap(spacing: 26, runSpacing: 20, children: [
              Pulsante('Riprova', autofocus: true, onPressed: state.search),
              Pulsante('Scrivi l’indirizzo', onPressed: () => open(context, const AddressScreen())),
              if (state.update != null) const AggiornaSuperExp(),
              const Pulsante('Esci', onPressed: SystemNavigator.pop),
            ]),
          // Per chi aiuta: una foto di questa schermata basta a capire che cosa è successo.
          if (!found && state.report != null) ...[
            const SizedBox(height: 40),
            SizedBox(
              width: 860,
              child: Text(
                'SuperExp${appVersion.isEmpty ? '' : ' $appVersion'}: ${state.report!.details}.',
                maxLines: 4, overflow: TextOverflow.ellipsis,
                style: Tema.base.copyWith(fontSize: 24, color: Tema.testoTenue),
              ),
            ),
          ],
        ]),
      ),
      if (!narrow) sign,
    ]);
  }
}

/// Il marchio in grande: il punto pulsa mentre si cerca il PC e resta spento se non si trova.
class _Sign extends StatefulWidget {
  const _Sign({required this.searching, required this.size});
  final bool searching;
  final double size;
  @override
  State<_Sign> createState() => _SignState();
}

class _SignState extends State<_Sign> with SingleTickerProviderStateMixin {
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
        dimension: widget.size,
        child: Stack(clipBehavior: Clip.none, children: [
          Marchio(size: widget.size, acceso: widget.searching),
          if (widget.searching)
            Positioned(
              left: widget.size * 203 / 240 - 170, top: widget.size * 36 / 240 - 170,
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (_, _) => CustomPaint(
                  size: const Size.square(340),
                  painter: PuntoAcceso(Tinte.neutre.luce, raggio: widget.size * 21 / 240, alone: .35 + .65 * Curves.easeInOut.transform(_pulse.value)),
                ),
              ),
            ),
        ]),
      );
}
