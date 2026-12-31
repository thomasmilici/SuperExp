import 'dart:io';

import 'package:flutter/widgets.dart';

import 'tema.dart';

class Sfondo extends StatelessWidget {
  const Sfondo({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ColoredBox(color: Tema.fondo, child: SizedBox.expand(child: child));
}

/// Elemento selezionabile: bordo bianco quando ha la selezione, A o clic per attivarlo.
class Selezionabile extends StatefulWidget {
  const Selezionabile({super.key, required this.child, required this.onPressed, this.onSelected, this.autofocus = false, this.radius = Tema.raggio, this.focusNode});

  final Widget child;
  final VoidCallback onPressed;
  final VoidCallback? onSelected;
  final bool autofocus;
  final double radius;
  final FocusNode? focusNode;

  @override
  State<Selezionabile> createState() => _SelezionabileState();
}

class _SelezionabileState extends State<Selezionabile> {
  bool _focused = false;

  void _onFocus(bool focused) {
    setState(() => _focused = focused);
    if (!focused) return;
    widget.onSelected?.call();
    Scrollable.ensureVisible(context, alignment: .5, duration: Tema.breve, curve: Tema.curva);
  }

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        onFocusChange: _onFocus,
        mouseCursor: SystemMouseCursors.click,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed())},
        child: GestureDetector(
          onTap: widget.onPressed,
          child: Stack(clipBehavior: Clip.none, children: [
            widget.child,
            Positioned.fill(
              left: -11, top: -11, right: -11, bottom: -11,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _focused ? 1 : 0,
                  duration: Tema.breve,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: Tema.fuoco, width: Tema.bordoFuoco),
                      borderRadius: BorderRadius.circular(widget.radius + 11),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      );
}

class Pulsante extends StatelessWidget {
  const Pulsante(this.label, {super.key, required this.onPressed, this.primary = false, this.autofocus = false});
  final String label;
  final VoidCallback onPressed;
  final bool primary, autofocus;

  @override
  Widget build(BuildContext context) => Selezionabile(
        onPressed: onPressed,
        autofocus: autofocus,
        radius: 38,
        child: Container(
          height: 76,
          padding: const EdgeInsets.symmetric(horizontal: 48),
          decoration: BoxDecoration(
            gradient: primary ? Tema.sfumatura : null,
            color: primary ? null : Tema.superficieAlta,
            borderRadius: BorderRadius.circular(38),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: Tema.base.copyWith(fontSize: 28, fontWeight: FontWeight.w700, color: primary ? Tema.testoSuChiaro : Tema.testo)),
          ]),
        ),
      );
}

/// Riga di un elenco a tutta larghezza, per menu e impostazioni.
class Voce extends StatelessWidget {
  const Voce(this.label, {super.key, required this.onPressed, this.note, this.selected = false, this.autofocus = false});
  final String label;
  final String? note;
  final VoidCallback onPressed;
  final bool selected, autofocus;

  @override
  Widget build(BuildContext context) => Selezionabile(
        onPressed: onPressed,
        autofocus: autofocus,
        child: Container(
          constraints: const BoxConstraints(minHeight: 88),
          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 16),
          decoration: BoxDecoration(color: Tema.superficieAlta, borderRadius: BorderRadius.circular(Tema.raggio)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                Text(label, style: Tema.base.copyWith(fontSize: 30, fontWeight: FontWeight.w600)),
                if (note != null) Text(note!, style: Tema.tenue.copyWith(fontSize: 25)),
              ]),
            ),
            if (selected) const Spunta(),
          ]),
        ),
      );
}

class Spunta extends StatelessWidget {
  const Spunta({super.key, this.color = Tema.buono, this.size = 26});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _SpuntaPainter(color));
}

class _SpuntaPainter extends CustomPainter {
  _SpuntaPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) => canvas.drawPath(
      Path()..moveTo(s.width * .17, s.height * .52)..lineTo(s.width * .4, s.height * .75)..lineTo(s.width * .84, s.height * .29),
      Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = s.width * .13);
  @override
  bool shouldRepaint(_SpuntaPainter old) => old.color != color;
}

/// Marchio disegnato: due tratti incrociati e un punto.
class Marchio extends StatelessWidget {
  const Marchio({super.key, this.size = 52});
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _MarchioPainter());
}

class _MarchioPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 100;
    Paint stroke(List<Color> colors) => Paint()
      ..shader = LinearGradient(colors: colors).createShader(Offset.zero & s)
      ..strokeWidth = 17 * u
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(28 * u, 34 * u), Offset(64 * u, 80 * u), stroke(const [Color(0xFF8B8FF8), Color(0xFF5257DC)]));
    canvas.drawLine(Offset(70 * u, 30 * u), Offset(26 * u, 82 * u), stroke(const [Color(0xFF6F9BF9), Color(0xFF4FD6F7)]));
    canvas.drawCircle(Offset(84 * u, 15 * u), 7 * u, Paint()..color = Tema.testo);
  }

  @override
  bool shouldRepaint(_MarchioPainter old) => false;
}

class BarraAlta extends StatelessWidget {
  const BarraAlta({super.key, required this.status, required this.ok, required this.time});
  final String status, time;
  final bool ok;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 120,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
          child: Row(children: [
            const Marchio(),
            const SizedBox(width: 16),
            Text('SuperExp', style: Tema.base.copyWith(fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: -1)),
            const Spacer(),
            if (ok) const Spunta() else Text('!', style: Tema.base.copyWith(color: Tema.attenzione, fontWeight: FontWeight.w700)),
            const SizedBox(width: 12),
            Text(status),
            const SizedBox(width: 36),
            Text(time, style: Tema.numeri),
          ]),
        ),
      );
}

class BarraComandi extends StatelessWidget {
  const BarraComandi({super.key, required this.hints, this.menu});
  final List<(String, String)> hints;
  final String? menu;

  static Widget _key(String label, double width) => Container(
        width: width,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Tema.testo, borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: Tema.base.copyWith(fontSize: 22, height: 1, fontWeight: FontWeight.w700, color: Tema.fondo)),
      );

  @override
  Widget build(BuildContext context) => Container(
        height: 80,
        color: Tema.barra,
        padding: const EdgeInsets.symmetric(horizontal: Tema.margine),
        child: Row(children: [
          if (menu != null) ...[_key('≡', 60), const SizedBox(width: 14), Text(menu!)],
          const Spacer(),
          for (final (key, label) in hints) ...[const SizedBox(width: 44), _key(key, 40), const SizedBox(width: 12), Text(label)],
        ]),
      );
}

class Schede extends StatelessWidget {
  const Schede({super.key, required this.labels, required this.active, required this.onChanged});
  final List<String> labels;
  final int active;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Row(children: [
        for (final (i, label) in labels.indexed)
          GestureDetector(
            onTap: () => onChanged(i),
            child: Container(
              margin: const EdgeInsets.only(right: 14),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              decoration: BoxDecoration(color: i == active ? Tema.selezionato : null, borderRadius: BorderRadius.circular(6)),
              child: Text(label, style: i == active ? Tema.base.copyWith(fontWeight: FontWeight.w700) : Tema.tenue),
            ),
          ),
      ]);
}

/// Locandina, oppure un riquadro con il titolo finché l'immagine non arriva.
class Locandina extends StatelessWidget {
  const Locandina({super.key, required this.title, this.image, this.width, this.height, this.position});
  final String title;
  final File? image;
  final double? width, height;
  final int? position;
  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: Tema.superficieAlta,
      padding: const EdgeInsets.all(20),
      alignment: Alignment.bottomLeft,
      child: Text(title, maxLines: 4, overflow: TextOverflow.ellipsis, style: Tema.base.copyWith(fontWeight: FontWeight.w700)),
    );
    return Semantics(
      label: title,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Tema.raggio),
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(fit: StackFit.expand, children: [
            if (image == null)
              placeholder
            else
              Image.file(image!, fit: BoxFit.cover, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => placeholder),
            if (position != null)
              Positioned(
                left: 14, top: 14,
                child: Container(
                  width: 44, height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Tema.barra, borderRadius: BorderRadius.circular(6)),
                  child: Text('$position', style: Tema.numeri.copyWith(fontSize: 24)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Immagine di sfondo del gioco, scurita a sinistra dove sta il testo.
class SfondoGioco extends StatelessWidget {
  const SfondoGioco({super.key, this.image, this.strong = false});
  final File? image;

  /// Più scuro, per le schermate con molto testo.
  final bool strong;
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Tema.superficie),
        if (image != null)
          Image.file(image!, fit: BoxFit.cover, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => const SizedBox()),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Tema.barra.withValues(alpha: strong ? .95 : .9), Tema.barra.withValues(alpha: strong ? .92 : .6), Tema.barra.withValues(alpha: strong ? .35 : 0), Tema.barra.withValues(alpha: strong ? .35 : 0)],
              stops: const [0, .5, .85, 1],
            ),
          ),
        ),
      ]);
}
