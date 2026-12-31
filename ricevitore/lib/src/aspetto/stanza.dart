import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'scena.dart';
import 'tema.dart';

/// Fondo di una schermata, con l'immagine e i colori del gioco. Chi sta dentro legge i colori con [Stanza.of].
class Stanza extends StatefulWidget {
  const Stanza({super.key, required this.child, this.copertina, this.sfondo, this.spenta = false, this.proiezione = Proiezione.sfondo, this.velo = 0});

  final Widget child;
  final File? copertina, sfondo;

  /// Il PC non risponde: la stanza perde i colori.
  final bool spenta;
  final Proiezione proiezione;

  /// Quanto coprire l'immagine con il colore di fondo, per le schermate piene di locandine.
  final double velo;

  static Tinte of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Tinte>()?.tinte ?? Tinte.neutre;

  /// Per leggere i colori una volta sola, fuori dalla costruzione della schermata.
  static Tinte leggi(BuildContext context) => context.getInheritedWidgetOfExactType<_Tinte>()?.tinte ?? Tinte.neutre;

  @override
  State<Stanza> createState() => _StanzaState();
}

class _StanzaState extends State<Stanza> with TickerProviderStateMixin {
  // Chi scorre veloce la fila non deve far preparare ogni sfondo che attraversa.
  static const _attesa = Duration(milliseconds: 110);

  late final _cambio = AnimationController(vsync: this, duration: const Duration(milliseconds: 480), value: 1);
  late final _grigio = AnimationController(vsync: this, duration: const Duration(milliseconds: 700), value: widget.spenta ? 1 : 0);
  Scena _prima = Scena.vuota, _ora = Scena.vuota;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _carica();
  }

  @override
  void didUpdateWidget(Stanza old) {
    super.didUpdateWidget(old);
    if (old.spenta != widget.spenta) widget.spenta ? _grigio.forward() : _grigio.reverse();
    if (old.copertina?.path != widget.copertina?.path || old.sfondo?.path != widget.sfondo?.path) {
      _timer?.cancel();
      _timer = Timer(_attesa, _carica);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _cambio.dispose();
    _grigio.dispose();
    super.dispose();
  }

  Future<void> _carica() async {
    final copertina = widget.copertina, sfondo = widget.sfondo;
    final scena = await Scena.di(copertina, sfondo, widget.proiezione);
    if (!mounted || copertina?.path != widget.copertina?.path || sfondo?.path != widget.sfondo?.path || identical(scena, _ora)) return;
    setState(() {
      _prima = _ora;
      _ora = scena;
    });
    _cambio.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_cambio, _grigio]),
        builder: (context, child) {
          final t = Tema.entrata.transform(_cambio.value), g = _grigio.value;
          final colori = Tinte.lerp(_prima.tinte, _ora.tinte, t);
          final tinte = g == 0 ? colori : Tinte.lerp(colori, colori.spente, g);
          return _Tinte(
            tinte: tinte,
            child: Stack(fit: StackFit.expand, children: [
              RepaintBoundary(child: CustomPaint(painter: _Fondo(_prima.immagine, _ora.immagine, t, g, tinte.fondo, widget.velo))),
              child!,
            ]),
          );
        },
        child: widget.child,
      );
}

class _Tinte extends InheritedWidget {
  const _Tinte({required this.tinte, required super.child});
  final Tinte tinte;
  @override
  bool updateShouldNotify(_Tinte old) => old.tinte != tinte;
}

class _Fondo extends CustomPainter {
  _Fondo(this.prima, this.ora, this.t, this.grigio, this.fondo, this.velo);
  final ui.Image? prima, ora;
  final double t, grigio, velo;
  final Color fondo;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(fondo, BlendMode.src);
    if (t < 1) _immagine(canvas, size, prima, 1);
    if (ora == null) {
      canvas.drawRect(Offset.zero & size, Paint()..color = fondo.withValues(alpha: t));
    } else {
      _immagine(canvas, size, ora, t);
    }
    if (velo > 0) canvas.drawRect(Offset.zero & size, Paint()..color = fondo.withValues(alpha: velo));
  }

  void _immagine(Canvas canvas, Size size, ui.Image? immagine, double opaca) {
    if (immagine == null) return;
    final misura = Size(immagine.width + .0, immagine.height + .0);
    final taglio = applyBoxFit(BoxFit.cover, misura, size).source;
    canvas.drawImageRect(immagine, Alignment.topCenter.inscribe(taglio, Offset.zero & misura), Offset.zero & size,
        Paint()..filterQuality = FilterQuality.medium..color = Color.fromRGBO(0, 0, 0, opaca)..colorFilter = grigio == 0 ? null : spegni(grigio));
  }

  @override
  bool shouldRepaint(_Fondo old) =>
      old.prima != prima || old.ora != ora || old.t != t || old.grigio != grigio || old.fondo != fondo || old.velo != velo;
}

/// Toglie colore e un po' di luce a un'immagine. [q] va da 0 (com'è) a 1 (PC spento).
ColorFilter spegni(double q) {
  final s = 1 - q, luce = 1 - .32 * q;
  double v(double peso, bool stesso) => luce * (peso * (1 - s) + (stesso ? s : 0));
  return ColorFilter.matrix([
    v(.2126, true), v(.7152, false), v(.0722, false), 0, 0,
    v(.2126, false), v(.7152, true), v(.0722, false), 0, 0,
    v(.2126, false), v(.7152, false), v(.0722, true), 0, 0,
    0, 0, 0, 1, 0,
  ]);
}
