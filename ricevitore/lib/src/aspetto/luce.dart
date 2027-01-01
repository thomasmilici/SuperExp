import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'tema.dart';

/// Elemento che si può scegliere: quando ha la selezione si accende.
///
/// [builder] riceve quanto è acceso, da 0 a 1.
class Selezionabile extends StatefulWidget {
  const Selezionabile({
    super.key, required this.builder, required this.onPressed, this.onSelected, this.autofocus = false,
    this.scala = 1, this.spinta = 0, this.dueTocchi = false,
  });

  final Widget Function(BuildContext context, double acceso) builder;
  final VoidCallback onPressed;
  final VoidCallback? onSelected;
  final bool autofocus;

  /// Quanto cresce e di quanto si sposta di lato quando è acceso.
  final double scala, spinta;

  /// Con il dito il primo tocco sceglie e il secondo conferma: per le voci che avviano qualcosa di lungo.
  final bool dueTocchi;

  static _SelezionabileState? _attivo;
  static Offset _centro = const Offset(960, 540);

  /// Centro della voce scelta, o dell'ultima che lo era. Da qui si aprono le schermate nuove.
  static Offset get centro => _centro = _attivo?._posto() ?? _centro;

  @override
  State<Selezionabile> createState() => _SelezionabileState();
}

class _SelezionabileState extends State<Selezionabile> {
  bool _scelto = false;

  void _onFocus(bool scelto) {
    setState(() => _scelto = scelto);
    if (!scelto) {
      if (Selezionabile._attivo == this) {
        Selezionabile._centro = _posto() ?? Selezionabile._centro;
        Selezionabile._attivo = null;
      }
      return;
    }
    Selezionabile._attivo = this;
    widget.onSelected?.call();
    Scrollable.ensureVisible(context, alignment: .5, duration: Tema.breve, curve: Tema.curva);
  }

  @override
  void dispose() {
    if (Selezionabile._attivo == this) Selezionabile._attivo = null;
    super.dispose();
  }

  Offset? _posto() {
    if (!mounted) return null;
    final mia = context.findRenderObject() as RenderBox?, schermo = Navigator.maybeOf(context)?.context.findRenderObject() as RenderBox?;
    if (mia == null || schermo == null || !mia.attached || !mia.hasSize) return null;
    return schermo.globalToLocal(mia.localToGlobal(mia.size.center(Offset.zero)));
  }

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
        autofocus: widget.autofocus,
        onFocusChange: _onFocus,
        mouseCursor: SystemMouseCursors.click,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed())},
        child: Builder(
          builder: (context) => GestureDetector(
            onTapUp: (tocco) => widget.dueTocchi && !_scelto && tocco.kind != PointerDeviceKind.mouse ? Focus.of(context).requestFocus() : widget.onPressed(),
            child: _figura,
          ),
        ),
      );

  Widget get _figura => TweenAnimationBuilder(
        tween: Tween<double>(end: _scelto ? 1 : 0),
        duration: Tema.breve,
        curve: Tema.curva,
        builder: (context, acceso, _) => Transform(
          alignment: Alignment.center,
          transform: Matrix4.translationValues(widget.spinta * acceso, 0, 0)..scaleByDouble(1 + (widget.scala - 1) * acceso, 1 + (widget.scala - 1) * acceso, 1, 1),
          child: widget.builder(context, acceso),
        ),
      );
}

/// Punto bianco con il suo alone: pulsa mentre si cerca il PC.
class PuntoAcceso extends CustomPainter {
  const PuntoAcceso(this.colore, {this.alone = 1, this.raggio = 15});
  final Color colore;
  final double alone, raggio;

  @override
  void paint(Canvas canvas, Size size) {
    final centro = size.center(Offset.zero), tutto = Rect.fromCircle(center: centro, radius: size.width / 2);
    if (alone > 0) {
      canvas.drawCircle(centro, size.width / 2, Paint()
        ..shader = RadialGradient(colors: [colore.withValues(alpha: .75 * alone), colore.withValues(alpha: .26 * alone), colore.withValues(alpha: 0)], stops: const [0, .32, .7]).createShader(tutto));
    }
    canvas.drawCircle(centro, raggio, Paint()..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(PuntoAcceso old) => old.colore != colore || old.alone != alone || old.raggio != raggio;
}

/// Ritaglio circolare che si allarga dalla voce scelta: così si aprono le schermate.
class Apertura extends CustomClipper<Path> {
  const Apertura(this.centro, this.quanto);
  final Offset centro;
  final double quanto;

  @override
  Path getClip(Size size) {
    final lontano = Offset(max(centro.dx, size.width - centro.dx), max(centro.dy, size.height - centro.dy)).distance;
    return Path()..addOval(Rect.fromCircle(center: centro, radius: lontano * quanto));
  }

  @override
  bool shouldReclip(Apertura old) => old.centro != centro || old.quanto != quanto;
}
