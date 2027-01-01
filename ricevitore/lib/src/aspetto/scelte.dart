import 'dart:math';

import 'package:flutter/widgets.dart';

import 'componenti.dart';
import 'tema.dart';

/// Riga larga con una spiegazione, per decidere che cosa fare.
class Opzione extends StatelessWidget {
  const Opzione(this.label, {super.key, required this.note, required this.onPressed, this.autofocus = false});
  final String label, note;
  final VoidCallback onPressed;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Selezionabile(
        onPressed: onPressed,
        autofocus: autofocus,
        spinta: 14,
        builder: (context, acceso) => Container(
          height: 108,
          padding: const EdgeInsets.symmetric(horizontal: 40),
          decoration: BoxDecoration(color: tra(Stanza.of(context).piano.withValues(alpha: .8), Tema.acceso, acceso), borderRadius: BorderRadius.circular(54)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Tema.base.copyWith(fontSize: 32, height: 1.2, fontWeight: FontWeight.w700, color: tra(Tema.testo, Tema.nero, acceso))),
            Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tema.base.copyWith(fontSize: 25, height: 1.35, color: tra(Tema.testoTenue, Tema.neroTenue, acceso))),
          ]),
        ),
      );
}

/// Riga con un valore che si cambia con sinistra e destra. A passa al successivo e, dall'ultimo, torna al primo.
class Regolazione extends StatelessWidget {
  const Regolazione(this.label, {super.key, required this.values, required this.index, required this.onChanged, this.onSelected, this.autofocus = false});
  final String label;
  final List<String> values;
  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback? onSelected;
  final bool autofocus;

  void _muovi(BuildContext context, TraversalDirection direzione) {
    final passo = switch (direzione) { TraversalDirection.left => -1, TraversalDirection.right => 1, _ => 0 };
    if (passo == 0) {
      FocusManager.instance.primaryFocus?.focusInDirection(direzione);
    } else if (index + passo >= 0 && index + passo < values.length) {
      onChanged(index + passo);
    }
  }

  @override
  Widget build(BuildContext context) => Actions(
        actions: {DirectionalFocusIntent: CallbackAction<DirectionalFocusIntent>(onInvoke: (i) => _muovi(context, i.direction))},
        child: Selezionabile(
          onPressed: () => onChanged((index + 1) % values.length),
          onSelected: onSelected,
          autofocus: autofocus,
          spinta: 14,
          builder: (context, acceso) {
            final stretto = Tema.stretto(context);
            final colore = tra(Tema.testo, Tema.nero, acceso), stile = Tema.base.copyWith(fontSize: 31, fontWeight: FontWeight.w600, color: colore);
            Widget freccia(int verso, bool attiva) => CustomPaint(size: const Size.square(28), painter: _FrecciaPainter(colore.withValues(alpha: attiva ? 1 : .25), verso));
            return Container(
              height: 86,
              padding: const EdgeInsets.symmetric(horizontal: 40),
              decoration: BoxDecoration(color: tra(Stanza.of(context).piano.withValues(alpha: .8), Tema.acceso, acceso), borderRadius: BorderRadius.circular(43)),
              child: Row(children: [
                Expanded(child: Text(label, maxLines: stretto ? 2 : 1, overflow: TextOverflow.ellipsis, style: stretto ? stile.copyWith(fontSize: 27, height: 1.2) : stile)),
                SizedBox(
                  width: stretto ? 380 : 430,
                  child: Row(children: [
                    freccia(-1, index > 0),
                    Expanded(child: Text(values[index], maxLines: 1, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: stile)),
                    freccia(1, index < values.length - 1),
                  ]),
                ),
              ]),
            );
          },
        ),
      );
}

class _FrecciaPainter extends CustomPainter {
  const _FrecciaPainter(this.colore, this.verso);
  final Color colore;
  final int verso;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), w = s.width * .15 * verso, h = s.height * .29;
    canvas.drawPath(
        Path()..moveTo(c.dx - w, c.dy - h)..lineTo(c.dx + w, c.dy)..lineTo(c.dx - w, c.dy + h),
        Paint()..color = colore..style = PaintingStyle.stroke..strokeWidth = 3.2..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_FrecciaPainter old) => old.colore != colore || old.verso != verso;
}

/// Riquadro del pannello rapido. Senza [onPressed] informa soltanto e la selezione lo salta.
class Cella extends StatelessWidget {
  const Cella(this.label, {super.key, required this.value, required this.note, this.onPressed, this.autofocus = false, this.figura});
  final String label, value, note;
  final VoidCallback? onPressed;
  final bool autofocus;

  /// Disegno a destra del testo.
  final Widget? figura;

  @override
  Widget build(BuildContext context) => onPressed == null
      ? _riquadro(context, 0)
      : Selezionabile(onPressed: onPressed!, autofocus: autofocus, scala: 1.03, builder: _riquadro);

  Widget _riquadro(BuildContext context, double acceso) {
    final colore = tra(Tema.testo, Tema.nero, acceso);
    return Container(
      height: 192,
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 22),
      decoration: BoxDecoration(color: tra(Stanza.of(context).piano, Tema.acceso, acceso), borderRadius: BorderRadius.circular(26)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tema.base.copyWith(color: colore)),
            const Spacer(),
            FittedBox(fit: BoxFit.scaleDown, child: Text(value, maxLines: 1, style: Tema.titolo(46, larghezza: 88, peso: 700, colore: colore).copyWith(height: 1.1))),
            const SizedBox(height: 4),
            Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tema.base.copyWith(fontSize: 25, height: 1.3, color: tra(Tema.testoTenue, Tema.neroTenue, acceso))),
          ]),
        ),
        ?figura,
      ]),
    );
  }
}

/// Una colonna per ogni giorno della settimana.
class Settimana extends StatelessWidget {
  const Settimana(this.minuti, {super.key});
  final List<int> minuti;

  @override
  Widget build(BuildContext context) {
    final massimo = minuti.fold(1, max);
    return Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
      for (final (i, m) in minuti.indexed)
        Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            Container(
              width: 26, height: 14 + 94 * m / massimo,
              decoration: BoxDecoration(
                color: m == 0 ? Tema.filo : null,
                gradient: m == 0 ? null : LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: Tema.sfumatura.colors),
                borderRadius: BorderRadius.circular(13),
              ),
            ),
            const SizedBox(height: 8),
            Text('LMMGVSD'[i], style: Tema.base.copyWith(fontSize: 21, height: 1)),
          ]),
        ),
    ]);
  }
}

/// Tasto della tastiera su schermo.
class Lettera extends StatelessWidget {
  const Lettera(this.label, {super.key, required this.onPressed, this.autofocus = false});
  final String label;
  final VoidCallback onPressed;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Selezionabile(
        onPressed: onPressed,
        autofocus: autofocus,
        scala: label.length == 1 ? 1.1 : 1.04,
        builder: (context, acceso) => Container(
          height: 84,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: tra(Stanza.of(context).piano, Tema.acceso, acceso), borderRadius: BorderRadius.circular(20)),
          child: Text(label, style: Tema.base.copyWith(fontSize: 32, fontWeight: FontWeight.w700, color: tra(Tema.testo, Tema.nero, acceso))),
        ),
      );
}
