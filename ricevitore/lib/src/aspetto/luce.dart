import 'dart:math';

import 'package:flutter/widgets.dart';

import 'stanza.dart';
import 'tema.dart';

/// Elemento che si può scegliere: quando ha la selezione si accende e il punto di luce gli va accanto.
///
/// [builder] riceve quanto è acceso, da 0 a 1.
class Selezionabile extends StatefulWidget {
  const Selezionabile({
    super.key, required this.builder, required this.onPressed, this.onSelected, this.autofocus = false,
    this.scala = 1, this.spinta = 0, this.distacco = 4,
  });

  final Widget Function(BuildContext context, double acceso) builder;
  final VoidCallback onPressed;
  final VoidCallback? onSelected;
  final bool autofocus;

  /// Quanto cresce e di quanto si sposta di lato quando è acceso.
  final double scala, spinta;

  /// Distanza del punto di luce dall'angolo.
  final double distacco;

  @override
  State<Selezionabile> createState() => _SelezionabileState();
}

class _SelezionabileState extends State<Selezionabile> {
  final _aggancio = LayerLink();
  bool _scelto = false;

  void _onFocus(bool scelto) {
    setState(() => _scelto = scelto);
    if (!scelto) {
      if (Luce._su.value == this) Luce._su.value = null;
      return;
    }
    Luce._su.value = this;
    widget.onSelected?.call();
    Scrollable.ensureVisible(context, alignment: .5, duration: Tema.breve, curve: Tema.curva);
  }

  @override
  void dispose() {
    if (Luce._su.value == this) Luce._su.value = null;
    super.dispose();
  }

  /// Dove sta il punto rispetto all'angolo in alto a destra.
  Offset get _angolo {
    final misura = (context.findRenderObject() as RenderBox?)?.size ?? Size.zero;
    final cresce = misura / 2 * (widget.scala - 1);
    return Offset(cresce.width + widget.spinta + widget.distacco, -cresce.height - widget.distacco);
  }

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
        autofocus: widget.autofocus,
        onFocusChange: _onFocus,
        mouseCursor: SystemMouseCursors.click,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed())},
        child: GestureDetector(
          onTap: widget.onPressed,
          child: CompositedTransformTarget(
            link: _aggancio,
            child: TweenAnimationBuilder(
              tween: Tween<double>(end: _scelto ? 1 : 0),
              duration: Tema.breve,
              curve: Tema.curva,
              builder: (context, acceso, _) => Transform(
                alignment: Alignment.center,
                transform: Matrix4.translationValues(widget.spinta * acceso, 0, 0)..scaleByDouble(1 + (widget.scala - 1) * acceso, 1 + (widget.scala - 1) * acceso, 1, 1),
                child: widget.builder(context, acceso),
              ),
            ),
          ),
        ),
      );
}

/// Il punto acceso del marchio: vola da una voce all'altra e si ferma in alto a destra, come un esponente.
///
/// Va messo una volta sola, sopra a tutte le schermate.
class Luce extends StatefulWidget {
  const Luce({super.key});

  static final _su = ValueNotifier<_SelezionabileState?>(null);

  /// Ultima posizione del punto. Da qui si aprono le schermate nuove.
  static Offset ultima = const Offset(960, 540);

  @override
  State<Luce> createState() => _LuceState();
}

class _LuceState extends State<Luce> with SingleTickerProviderStateMixin {
  late final _volo = AnimationController(vsync: this, value: 1);
  _SelezionabileState? _su;
  Offset _partenza = Offset.zero;
  Color _colore = Tinte.neutre.luce;

  @override
  void initState() {
    super.initState();
    Luce._su.addListener(_cambia);
    _cambia();
  }

  @override
  void dispose() {
    Luce._su.removeListener(_cambia);
    _volo.dispose();
    super.dispose();
  }

  // Le posizioni esistono solo dopo che la schermata è stata disposta.
  void _cambia() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final nuovo = Luce._su.value;
        if (nuovo == _su) return;
        final da = _punto(_su) ?? Luce.ultima, a = _punto(nuovo);
        setState(() {
          _su = nuovo;
          if (a == null) return;
          _partenza = da + _partenza * (1 - _avanzamento) - a;
          _colore = Stanza.leggi(nuovo!.context).luce;
          Luce.ultima = a;
        });
        if (a == null) return;
        final calmo = MediaQuery.disableAnimationsOf(context) || _partenza.distance < 2;
        _volo.duration = Duration(milliseconds: calmo ? 0 : min(200 + _partenza.distance * .12, 360).round());
        _volo.forward(from: 0);
      });

  double get _avanzamento => Tema.curva.transform(_volo.value);

  Offset? _punto(_SelezionabileState? voce) {
    if (voce == null || !voce.mounted) return null;
    final scatola = voce.context.findRenderObject() as RenderBox?, mia = context.findRenderObject() as RenderBox?;
    if (scatola == null || mia == null || !scatola.attached || !scatola.hasSize) return null;
    return mia.globalToLocal(scatola.localToGlobal(scatola.size.topRight(Offset.zero) + voce._angolo));
  }

  @override
  Widget build(BuildContext context) {
    final su = _su;
    if (su == null || !su.mounted) return const SizedBox();
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _volo,
        builder: (context, punto) {
          final resta = 1 - _avanzamento, slancio = sin(pi * _volo.value) * min(_partenza.distance / 260, 2.2);
          return Stack(children: [
            CompositedTransformFollower(
              link: su._aggancio,
              showWhenUnlinked: false,
              targetAnchor: Alignment.topRight,
              followerAnchor: Alignment.center,
              offset: su._angolo + _partenza * resta,
              child: Transform.rotate(
                angle: _partenza.direction,
                child: Transform.scale(scaleX: 1 + slancio * .6, scaleY: 1 - slancio * .12, child: punto),
              ),
            ),
          ]);
        },
        child: CustomPaint(size: const Size.square(148), painter: PuntoAcceso(_colore)),
      ),
    );
  }
}

/// Punto bianco con il suo alone.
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

/// Ritaglio circolare che si allarga dal punto di luce: così si aprono le schermate.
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
