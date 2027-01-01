import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';

import 'luce.dart';
import 'scena.dart';
import 'stanza.dart';
import 'tema.dart';
import 'titolo.dart';

export 'luce.dart';
export 'scena.dart' show Proiezione;
export 'stanza.dart';
export 'titolo.dart';

Color tra(Color spento, Color acceso, double t) => Color.lerp(spento, acceso, t)!;

/// Fondo di un elemento selezionabile: scuro con un filo chiaro, oppure acceso.
BoxDecoration _piano(BuildContext context, double acceso, double raggio, {double opaco = .82, bool filo = true}) => BoxDecoration(
      color: tra(Stanza.of(context).piano.withValues(alpha: opaco), Tema.acceso, acceso),
      borderRadius: BorderRadius.circular(raggio),
      border: filo ? Border.all(color: Tema.filo.withValues(alpha: Tema.filo.a * (1 - acceso)), width: 2) : null,
    );

class Pulsante extends StatelessWidget {
  const Pulsante(this.label, {super.key, required this.onPressed, this.onSelected, this.gioca = false, this.autofocus = false});
  final String label;
  final VoidCallback onPressed;
  final VoidCallback? onSelected;
  final bool gioca, autofocus;

  @override
  Widget build(BuildContext context) => Selezionabile(
        onPressed: onPressed,
        onSelected: onSelected,
        autofocus: autofocus,
        scala: 1.05,
        builder: (context, acceso) {
          final colore = tra(Tema.testo, Tema.nero, acceso);
          return Container(
            height: 84,
            padding: EdgeInsets.only(left: gioca ? 40 : 46, right: 46),
            decoration: _piano(context, acceso, 42),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (gioca) ...[CustomPaint(size: const Size(22, 26), painter: _GiocaPainter(colore)), const SizedBox(width: 18)],
              Text(label, style: Tema.base.copyWith(fontSize: 30, fontWeight: FontWeight.w700, color: colore)),
            ]),
          );
        },
      );
}

class _GiocaPainter extends CustomPainter {
  const _GiocaPainter(this.colore);
  final Color colore;
  @override
  void paint(Canvas canvas, Size s) => canvas.drawPath(
      Path()..moveTo(2, 2)..lineTo(s.width - 2, s.height / 2)..lineTo(2, s.height - 2)..close(),
      Paint()..color = colore..strokeWidth = 4..strokeJoin = StrokeJoin.round..style = PaintingStyle.fill);
  @override
  bool shouldRepaint(_GiocaPainter old) => old.colore != colore;
}

/// Riga di un menu.
class Voce extends StatelessWidget {
  const Voce(this.label, {super.key, required this.onPressed, this.note, this.autofocus = false});
  final String label;
  final String? note;
  final VoidCallback onPressed;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Selezionabile(
        onPressed: onPressed,
        autofocus: autofocus,
        spinta: 14,
        builder: (context, acceso) => Container(
          height: note == null ? 92 : 116,
          padding: const EdgeInsets.symmetric(horizontal: 36),
          decoration: BoxDecoration(color: Tema.acceso.withValues(alpha: acceso), borderRadius: BorderRadius.circular(58)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Tema.titolo(42, larghezza: 96, peso: 600, colore: tra(Tema.testo, Tema.nero, acceso)).copyWith(height: 1.15)),
            if (note != null)
              Text(note!, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tema.base.copyWith(fontSize: 25, height: 1.3, color: tra(Tema.testoTenue, Tema.neroTenue, acceso))),
          ]),
        ),
      );
}

/// Scheda di una scelta, con un disegno che la spiega. Dove lo spazio è poco "In uso" si riduce alla spunta.
class Carta extends StatelessWidget {
  const Carta({super.key, required this.title, required this.text, required this.figura, required this.onPressed, this.selected = false});
  final String title, text;
  final Widget Function(BuildContext context, Color colore) figura;
  final VoidCallback onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) => Selezionabile(
        onPressed: onPressed,
        autofocus: selected,
        scala: 1.03,
        builder: (context, acceso) {
          final colore = tra(Tema.testo, Tema.nero, acceso), fitta = Tema.fitto(context);
          final spunta = Spunta(color: tra(Tema.buono, Tema.nero, acceso));
          return Container(
            height: fitta ? 470 : 540,
            padding: EdgeInsets.symmetric(horizontal: 34, vertical: fitta ? 26 : 34),
            decoration: _piano(context, acceso, 30, opaco: 1, filo: false),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              figura(context, colore),
              SizedBox(height: fitta ? 14 : 26),
              Row(children: [
                Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(title, style: Tema.titolo(46, larghezza: 88, peso: 700, colore: colore).copyWith(height: 1.1)))),
                if (selected && fitta) ...[const SizedBox(width: 14), spunta],
              ]),
              const SizedBox(height: 10),
              Expanded(child: Text(text, maxLines: 4, overflow: TextOverflow.ellipsis, style: Tema.base.copyWith(fontSize: 26, color: tra(Tema.testoTenue, Tema.neroTenue, acceso)))),
              if (selected && !fitta)
                Row(children: [
                  spunta,
                  const SizedBox(width: 12),
                  Text('In uso', style: Tema.base.copyWith(fontWeight: FontWeight.w700, color: colore)),
                ]),
            ]),
          );
        },
      );
}

class Spunta extends StatelessWidget {
  const Spunta({super.key, this.color = Tema.buono, this.size = 28});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _SegnoPainter(color, true));
}

class _SegnoPainter extends CustomPainter {
  const _SegnoPainter(this.color, this.ok);
  final Color color;
  final bool ok;
  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 24;
    final penna = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 3 * u..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    if (ok) {
      canvas.drawPath(Path()..moveTo(4 * u, 12.5 * u)..lineTo(9.5 * u, 18 * u)..lineTo(20 * u, 7 * u), penna);
    } else {
      canvas
        ..drawPath(Path()..moveTo(12 * u, 4 * u)..lineTo(21.5 * u, 20 * u)..lineTo(2.5 * u, 20 * u)..close(), penna)
        ..drawLine(Offset(12 * u, 10 * u), Offset(12 * u, 14.2 * u), penna)
        ..drawLine(Offset(12 * u, 17 * u), Offset(12 * u, 17.1 * u), penna);
    }
  }

  @override
  bool shouldRepaint(_SegnoPainter old) => old.color != color || old.ok != ok;
}

/// Il marchio: una X e il suo esponente acceso. Il punto è spento quando il PC non risponde.
class Marchio extends StatelessWidget {
  const Marchio({super.key, this.size = 48, this.acceso = true});
  final double size;
  final bool acceso;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _MarchioPainter(acceso));
}

class _MarchioPainter extends CustomPainter {
  const _MarchioPainter(this.acceso);
  final bool acceso;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.width / 240);
    const tutto = Rect.fromLTWH(0, 0, 240, 240);
    Paint penna(double w) => Paint()..strokeWidth = w..strokeCap = StrokeCap.round..style = PaintingStyle.stroke;
    Shader tinta(Offset a, Offset b, List<Color> colori) => LinearGradient(
          begin: Alignment(a.dx / 120 - 1, a.dy / 120 - 1), end: Alignment(b.dx / 120 - 1, b.dy / 120 - 1), colors: colori).createShader(tutto);
    const da = Offset(58, 192), a = Offset(160, 76);
    canvas
      ..saveLayer(tutto, Paint())
      ..drawLine(const Offset(62, 92), const Offset(148, 190), penna(46)..shader = tinta(const Offset(50, 80), const Offset(160, 200), const [Color(0xFF8B8FF8), Color(0xFF5257DC)]))
      ..drawLine(da, a, penna(62)..blendMode = BlendMode.clear)
      ..drawLine(da, a, penna(46)..shader = tinta(const Offset(40, 200), const Offset(200, 40), const [Color(0xFF5257DC), Color(0xFF6F9BF9), Color(0xFF4FD6F7)]))
      ..drawLine(const Offset(52, 184), const Offset(152, 70), penna(6)..color = const Color(0x61FFFFFF))
      ..restore();
    canvas.drawCircle(const Offset(203, 36), acceso ? 21 : 17, acceso ? (Paint()..color = Tema.acceso) : (penna(8)..color = Tema.testoTenue));
  }

  @override
  bool shouldRepaint(_MarchioPainter old) => old.acceso != acceso;
}

class BarraAlta extends StatelessWidget {
  const BarraAlta({super.key, required this.status, required this.ok, required this.time, this.progress});
  final String status, time;
  final bool ok;

  /// Da 0 a 1, mentre arrivano le immagini.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final testo = Tema.base.copyWith(fontSize: 27, fontWeight: FontWeight.w600);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Tema.margine, 44, Tema.margine, 0),
      child: SizedBox(
        height: 48,
        child: Row(children: [
          Marchio(acceso: ok),
          const SizedBox(width: 14),
          Text('SuperExp', style: Tema.base.copyWith(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -1)),
          const Spacer(),
          if (progress != null) ...[Avanzamento(progress!), const SizedBox(width: 20)] else ...[
            CustomPaint(size: const Size.square(28), painter: _SegnoPainter(ok ? Tema.buono : Tema.attenzione, ok)),
            const SizedBox(width: 12),
          ],
          Text(status, style: testo),
          const SizedBox(width: 36),
          Text(time, style: testo),
        ]),
      ),
    );
  }
}

class Avanzamento extends StatelessWidget {
  const Avanzamento(this.quanto, {super.key, this.width = 180});
  final double quanto, width;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: width, height: 12,
          color: Tema.filo,
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: quanto.clamp(0, 1),
            heightFactor: 1,
            child: DecoratedBox(decoration: BoxDecoration(gradient: Tema.sfumatura, borderRadius: BorderRadius.circular(6))),
          ),
        ),
      );
}

/// Tasto del controller.
class Tasto extends StatelessWidget {
  const Tasto(this.label, {super.key, this.height = 40});
  final String label;
  final double height;
  @override
  Widget build(BuildContext context) => Container(
        height: height,
        constraints: BoxConstraints(minWidth: height),
        padding: EdgeInsets.symmetric(horizontal: height / 4),
        decoration: BoxDecoration(color: const Color(0x29F4FBFF), borderRadius: BorderRadius.circular(height / 2), border: Border.all(color: const Color(0x80F4FBFF), width: 2)),
        child: Center(
          widthFactor: 1,
          child: _disegni.contains(label)
              ? CustomPaint(size: Size(height * (label == rapido ? .5 : .8), height * .5), painter: _TastoPainter(label))
              : Text(label, style: Tema.base.copyWith(fontSize: height * .52, height: 1, fontWeight: FontWeight.w700)),
        ),
      );

  /// Segni che nei caratteri di SuperExp non ci sono: si disegnano.
  static const rapido = '⧉', lati = '◂▸';
  static const _disegni = {rapido, lati};
}

class _TastoPainter extends CustomPainter {
  const _TastoPainter(this.label);
  final String label;
  @override
  void paint(Canvas canvas, Size s) {
    final penna = Paint()..color = Tema.testo..strokeWidth = s.height * .11..strokeJoin = StrokeJoin.round;
    final u = s.height;
    if (label == Tasto.rapido) {
      penna.style = PaintingStyle.stroke;
      canvas
        ..drawRect(Rect.fromLTWH(u * .32, u * .06, u * .62, u * .62), penna)
        ..drawPath(Path()..moveTo(u * .32, u * .32)..lineTo(u * .06, u * .32)..lineTo(u * .06, u * .94)..lineTo(u * .68, u * .94)..lineTo(u * .68, u * .68), penna);
    } else {
      final w = s.width;
      canvas
        ..drawPath(Path()..moveTo(w * .38, u * .15)..lineTo(w * .06, u * .5)..lineTo(w * .38, u * .85)..close(), penna)
        ..drawPath(Path()..moveTo(w * .62, u * .15)..lineTo(w * .94, u * .5)..lineTo(w * .62, u * .85)..close(), penna);
    }
  }

  @override
  bool shouldRepaint(_TastoPainter old) => old.label != label;
}

/// I comandi in basso, sempre uguali e sempre allo stesso posto.
class BarraComandi extends StatelessWidget {
  const BarraComandi({super.key, required this.hints, this.menu, this.rapido = false, this.onTocco});
  final List<(String, String)> hints;
  final String? menu;

  /// Da qui si apre il pannello rapido.
  final bool rapido;

  /// Senza controller ogni comando si può toccare: riceve il tasto disegnato.
  final ValueChanged<String>? onTocco;

  @override
  Widget build(BuildContext context) {
    Widget comando(String tasto, String testo) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTocco == null ? null : () => onTocco!(tasto),
          // Lo spazio intorno fa parte del comando: un dito è più largo del testo.
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Tasto(tasto),
              if (testo.isNotEmpty) const SizedBox(width: 12),
              if (testo.isNotEmpty) Text(testo, style: Tema.base.copyWith(fontSize: 25, fontWeight: FontWeight.w600)),
            ]),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tema.margine - 22),
      child: SizedBox(
        height: 100,
        child: Row(children: [
          if (menu != null) comando('≡', menu!),
          if (rapido) comando(Tasto.rapido, Tema.stretto(context) ? '' : 'Pannello rapido'),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Row(children: [for (final (tasto, testo) in hints) comando(tasto, testo)]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Gruppi della Home, che si cambiano con L1 e R1.
class Schede extends StatelessWidget {
  const Schede({super.key, required this.labels, required this.active, required this.onChanged});

  /// Spazio vuoto, sopra e sotto, che fa parte delle schede.
  static const spazio = 16.0;
  final List<String> labels;
  final int active;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        const Tasto('L1', height: 34),
        const SizedBox(width: 16),
        for (final (i, label) in labels.indexed)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(i),
            // Lo spazio sopra e sotto si tocca: un dito è più alto della scritta.
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: spazio),
              child: Container(
                margin: const EdgeInsets.only(right: 10),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
                decoration: BoxDecoration(color: i == active ? Tema.velo : null, borderRadius: BorderRadius.circular(27)),
                child: Text(label, style: Tema.base.copyWith(fontWeight: i == active ? FontWeight.w800 : FontWeight.w600, color: i == active ? Tema.testo : Tema.testoTenue)),
              ),
            ),
          ),
        const SizedBox(width: 6),
        const Tasto('R1', height: 34),
      ]);
}

/// Locandina da scegliere. Quando è accesa cresce e ha un bordo chiaro.
class Locandina extends StatelessWidget {
  const Locandina({super.key, required this.title, required this.onPressed, this.onSelected, this.image, this.width, this.height, this.position, this.autofocus = false, this.spenta = false, this.segno = false, this.dueTocchi = true});
  final String title;
  final VoidCallback onPressed;
  final VoidCallback? onSelected;
  final File? image;
  final double? width, height;

  /// Posto nella fila.
  final int? position;
  final bool autofocus, spenta;

  /// Il gioco è già nella raccolta che si sta riempiendo.
  final bool segno;

  /// Con il dito il primo tocco la sceglie, il secondo la apre.
  final bool dueTocchi;

  @override
  Widget build(BuildContext context) => Selezionabile(
        onPressed: onPressed,
        onSelected: onSelected,
        autofocus: autofocus,
        scala: 1.09,
        dueTocchi: dueTocchi,
        builder: (context, acceso) => SizedBox(
          width: width,
          height: height,
          child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
            Semantics(label: title, image: true, child: ClipRRect(borderRadius: BorderRadius.circular(Tema.raggio), child: _figura())),
            if (position != null) Positioned(left: 12, top: 12, child: _tondo(Text('$position', style: Tema.titolo(23, larghezza: 88, peso: 700).copyWith(height: 1)))),
            if (segno) Positioned(right: 12, top: 12, child: _tondo(const Spunta(size: 24))),
            if (acceso > 0)
              Positioned(
                left: -9, top: -9, right: -9, bottom: -9,
                child: DecoratedBox(
                  decoration: BoxDecoration(border: Border.all(color: Tema.acceso.withValues(alpha: acceso), width: 5), borderRadius: BorderRadius.circular(Tema.raggio + 8)),
                ),
              ),
          ]),
        ),
      );

  Widget _figura() {
    final senza = _SenzaLocandina(title, spenta: spenta);
    if (image == null) return senza;
    final foto = Image.file(image!, fit: BoxFit.cover, cacheWidth: 480, gaplessPlayback: true, filterQuality: FilterQuality.medium, errorBuilder: (_, _, _) => senza);
    return spenta ? ColorFiltered(colorFilter: spegni(1), child: foto) : foto;
  }

  static Widget _tondo(Widget child) => Container(
        constraints: const BoxConstraints(minWidth: 42, minHeight: 42, maxHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: const Color(0xD104080E), borderRadius: BorderRadius.circular(21)),
        child: Center(widthFactor: 1, child: child),
      );
}

/// Finché la locandina non arriva, il titolo la riempie parola per parola.
class _SenzaLocandina extends StatelessWidget {
  const _SenzaLocandina(this.title, {this.spenta = false});
  final String title;
  final bool spenta;

  /// Parole corte insieme, il resto una per riga.
  static List<String> _righe(String title) {
    final righe = <String>[];
    for (final parola in title.trim().split(RegExp(r'\s+'))) {
      final ultima = righe.lastOrNull;
      if (ultima != null && (ultima.length < 4 || parola.length < 3) && ultima.length + parola.length < 9) {
        righe.last = '$ultima $parola';
      } else {
        righe.add(parola);
      }
    }
    return righe.length <= 5 ? righe : [...righe.take(4), '…'];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final tinta = title.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0xFFFFFF) % 360 * pi / 180;
        final righe = _righe(title), largo = box.maxWidth - box.maxWidth * .145;
        final corpo = min(box.maxWidth * .26, (box.maxHeight - 40) / righe.length / .98);
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: const Alignment(-.4, -1), end: const Alignment(.4, 1), colors: [oklch(.42, spenta ? .005 : .09, tinta), oklch(.2, spenta ? .005 : .06, tinta)]),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: box.maxWidth * .07, vertical: 18),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final riga in righe)
                // Una parola lunghissima supera anche il carattere più stretto: in quel caso si rimpicciolisce.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(riga, maxLines: 1, style: Tema.titolo(corpo, larghezza: Titolo.adatta(riga, largo, corpo))),
                ),
            ]),
          ),
        );
      });
}

/// Ultimo posto della fila, per aggiungere un gioco.
class Aggiungi extends StatelessWidget {
  const Aggiungi({super.key, required this.onPressed, this.width = 220});
  final VoidCallback onPressed;
  final double width;
  @override
  Widget build(BuildContext context) => Selezionabile(
        onPressed: onPressed,
        scala: 1.05,
        builder: (context, acceso) {
          final colore = tra(Tema.testo, Tema.nero, acceso);
          return Container(
            width: width,
            decoration: BoxDecoration(
              color: Tema.acceso.withValues(alpha: acceso),
              borderRadius: BorderRadius.circular(Tema.raggio),
              border: Border.all(color: const Color(0x47F4FBFF), width: 3),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              CustomPaint(size: const Size.square(34), painter: _PiuPainter(colore)),
              const SizedBox(height: 18),
              Text('Aggiungi\nun gioco', textAlign: TextAlign.center, style: Tema.base.copyWith(fontSize: 25, height: 1.25, fontWeight: FontWeight.w600, color: colore)),
            ]),
          );
        },
      );
}

class _PiuPainter extends CustomPainter {
  const _PiuPainter(this.colore);
  final Color colore;
  @override
  void paint(Canvas canvas, Size s) {
    final penna = Paint()..color = colore..strokeWidth = 4..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(Offset(s.width / 2, 2), Offset(s.width / 2, s.height - 2), penna)
      ..drawLine(Offset(2, s.height / 2), Offset(s.width - 2, s.height / 2), penna);
  }

  @override
  bool shouldRepaint(_PiuPainter old) => old.colore != colore;
}
