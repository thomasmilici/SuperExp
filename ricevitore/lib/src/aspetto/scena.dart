import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'tema.dart';

/// Che cosa si proietta nella stanza. Se manca un'immagine si usa l'altra.
enum Proiezione {
  /// Lo sfondo largo, in alto.
  sfondo,

  /// La copertina, alta quanto lo schermo, sul lato destro.
  copertina,

  /// Soltanto la luce dell'immagine, per le schermate che la mostrano già altrove.
  alone,
}

/// Colori e immagine di fondo di un gioco, pronti da disegnare.
///
/// Sfocatura, dissolvenze e ombre si calcolano una volta sola: a ogni fotogramma la grafica integrata
/// disegna una sola immagine.
class Scena {
  const Scena(this.tinte, this.immagine);
  static const vuota = Scena(Tinte.neutre, null);

  final Tinte tinte;
  final ui.Image? immagine;

  static const _massimo = 8;
  static final _pronte = <String, Future<Scena>>{};

  static Future<Scena> di(File? copertina, File? sfondo, [Proiezione proiezione = Proiezione.sfondo]) {
    if (copertina == null && sfondo == null) return Future.value(vuota);
    final chiave = '${copertina?.path}|${sfondo?.path}|${proiezione.name}';
    final scena = _pronte.remove(chiave) ?? _prepara(copertina, sfondo, proiezione);
    _pronte[chiave] = scena;
    if (_pronte.length > _massimo) _pronte.remove(_pronte.keys.first);
    return scena;
  }

  static Future<Scena> _prepara(File? copertina, File? sfondo, Proiezione proiezione) async {
    try {
      final tinte = tinteDa(await _miniatura(copertina ?? sfondo!, 24, 36));
      final alone = await _daPixel(_sfoca(await _miniatura(sfondo ?? copertina!, 128, 72), 128, 72, 9), 128, 72);
      if (proiezione == Proiezione.alone) return Scena(tinte, await _componi(tinte, alone));
      final alta = copertina != null && (proiezione == Proiezione.copertina || sfondo == null);
      final grande = await _apri(alta ? copertina : sfondo!);
      return Scena(tinte, await _componi(tinte, alone, grande: grande, alta: alta, intera: alta && proiezione == Proiezione.copertina));
    } on Exception {
      // Immagine rovinata: la stanza resta neutra.
      return vuota;
    }
  }

  /// [alta]: [grande] è una copertina. [intera]: si vede fino in basso, perché lì davanti non c'è altro.
  static Future<ui.Image> _componi(Tinte tinte, ui.Image alone, {ui.Image? grande, bool alta = false, bool intera = false}) {
    const tutto = Rect.fromLTWH(0, 0, 1920, 1080);
    final fondo = tinte.fondo;
    final registra = ui.PictureRecorder();
    final canvas = Canvas(registra)
      ..drawColor(fondo, BlendMode.src)
      ..drawImageRect(alone, Offset.zero & Size(alone.width + .0, alone.height + .0), tutto,
          Paint()..filterQuality = FilterQuality.medium..color = const Color(0x80FFFFFF));
    if (grande != null) {
      final zona = alta ? const Rect.fromLTWH(1200, 0, 720, 1080) : const Rect.fromLTWH(0, 0, 1920, 620);
      final misura = Size(grande.width + .0, grande.height + .0);
      final taglio = applyBoxFit(BoxFit.cover, misura, zona.size).source;
      const pieno = Color(0xFF000000), nulla = Color(0x00000000);
      final dissolvenza = alta
          ? const LinearGradient(colors: [nulla, Color(0x99000000), pieno], stops: [0, .16, .36])
          : const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [pieno, pieno, nulla], stops: [0, .58, 1]);
      canvas
        ..saveLayer(zona, Paint())
        // Le copertine sono spesso piccole: ingrandite, con la qualità alta non si vedono i quadretti.
        ..drawImageRect(grande, Alignment.topCenter.inscribe(taglio, Offset.zero & misura), zona, Paint()..filterQuality = alta ? FilterQuality.high : FilterQuality.medium)
        ..drawRect(zona, Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = dissolvenza.createShader(zona))
        ..restore();
    }
    Color ombra(double a) => fondo.withValues(alpha: a);
    void vela(List<Color> colori, List<double> dove) => canvas.drawRect(tutto,
        Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colori, stops: dove).createShader(tutto));
    canvas.drawRect(tutto, Paint()..shader = LinearGradient(colors: [ombra(.88), ombra(.55), ombra(0)], stops: const [0, .34, .58]).createShader(tutto));
    // La copertina arriva dietro alla barra in alto e può essere chiara.
    if (alta) vela([ombra(.8), ombra(.5), ombra(0)], const [0, .08, .2]);
    vela([ombra(0), ombra(intera ? .86 : .78), fondo], intera ? const [.74, .93, 1] : const [.46, .66, 1]);
    final disegno = registra.endRecording();
    return disegno.toImage(1920, 1080).whenComplete(disegno.dispose);
  }

  static Future<ui.Image> _apri(File file, {int? w, int? h}) async {
    final dati = await ui.ImmutableBuffer.fromFilePath(file.path);
    final codec = await ui.instantiateImageCodecFromBuffer(dati, targetWidth: w, targetHeight: h);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  static Future<ui.Image> _daPixel(Float64List rgb, int w, int h) async {
    final byte = Uint8List(w * h * 4);
    for (var i = 0; i < w * h; i++) {
      for (var c = 0; c < 3; c++) {
        byte[i * 4 + c] = rgb[i * 3 + c].round();
      }
      byte[i * 4 + 3] = 255;
    }
    final descrizione = ui.ImageDescriptor.raw(await ui.ImmutableBuffer.fromUint8List(byte), width: w, height: h, pixelFormat: ui.PixelFormat.rgba8888);
    return (await (await descrizione.instantiateCodec()).getNextFrame()).image;
  }

  /// Legge l'immagine quattro volte più grande e ne fa la media: rimpicciolire di colpo salterebbe dei colori.
  static Future<Float64List> _miniatura(File file, int w, int h) async {
    final immagine = await _apri(file, w: w * 4, h: h * 4);
    final byte = (await immagine.toByteData())!;
    immagine.dispose();
    final rgb = Float64List(w * h * 3);
    for (var y = 0; y < h * 4; y++) {
      for (var x = 0; x < w * 4; x++) {
        for (var c = 0; c < 3; c++) {
          rgb[(y ~/ 4 * w + x ~/ 4) * 3 + c] += byte.getUint8((y * w * 4 + x) * 4 + c) / 16;
        }
      }
    }
    return rgb;
  }

  /// Tre medie mobili per direzione equivalgono quasi a una sfocatura gaussiana.
  static Float64List _sfoca(Float64List dati, int w, int h, int raggio) {
    for (var giro = 0; giro < 3; giro++) {
      for (final (n, passo, righe, salto) in [(w, 3, h, w * 3), (h, w * 3, w, 3)]) {
        final nuovi = Float64List(dati.length);
        for (var r = 0; r < righe; r++) {
          for (var c = 0; c < 3; c++) {
            double leggi(int i) => dati[r * salto + i.clamp(0, n - 1) * passo + c];
            var somma = 0.0;
            for (var i = -raggio; i <= raggio; i++) {
              somma += leggi(i);
            }
            for (var i = 0; i < n; i++) {
              nuovi[r * salto + i * passo + c] = somma / (raggio * 2 + 1);
              somma += leggi(i + raggio + 1) - leggi(i - raggio);
            }
          }
        }
        dati = nuovi;
      }
    }
    return dati;
  }
}

/// Sceglie i colori della stanza dai pixel di una miniatura (tre valori da 0 a 255 per punto).
///
/// La tinta più presente tra gli scuri dà fondo e piano, la più viva tra i chiari dà la luce. Luminosità e
/// saturazione sono fissate in OKLCH, così il testo si legge con qualsiasi gioco.
Tinte tinteDa(Float64List rgb) {
  final n = rgb.length ~/ 3;
  final chiaro = Float64List(n), croma = Float64List(n), tinta = Float64List(n);
  double lineare(double v) => (v /= 255) <= .04045 ? v / 12.92 : pow((v + .055) / 1.055, 2.4).toDouble();
  for (var i = 0; i < n; i++) {
    final r = lineare(rgb[i * 3]), g = lineare(rgb[i * 3 + 1]), b = lineare(rgb[i * 3 + 2]);
    final l = _radice(.4122214708 * r + .5363325363 * g + .0514459929 * b);
    final m = _radice(.2119034982 * r + .6806995451 * g + .1073969566 * b);
    final s = _radice(.0883024619 * r + .2817188376 * g + .6299787005 * b);
    final a = 1.9779984951 * l - 2.4285922050 * m + .4505937099 * s, bb = .0259040371 * l + .7827717662 * m - .8086757660 * s;
    chiaro[i] = .2104542553 * l + .7936177850 * m - .0040720468 * s;
    croma[i] = sqrt(a * a + bb * bb);
    tinta[i] = atan2(bb, a);
  }

  (double, double) picco(double Function(int) peso) {
    const spicchi = 24;
    int spicchio(int i) => ((tinta[i] + pi) / (2 * pi) * spicchi).floor() % spicchi;
    final conta = Float64List(spicchi);
    for (var i = 0; i < n; i++) {
      conta[spicchio(i)] += peso(i);
    }
    double morbido(int k) => conta[k] + .5 * (conta[(k + 1) % spicchi] + conta[(k - 1) % spicchi]);
    var migliore = 0;
    for (var k = 1; k < spicchi; k++) {
      if (morbido(k) > morbido(migliore)) migliore = k;
    }
    var x = 0.0, y = 0.0, c = 0.0, totale = 1e-9;
    for (var i = 0; i < n; i++) {
      final distanza = (spicchio(i) - migliore) % spicchi;
      if (distanza > 1 && distanza < spicchi - 1) continue;
      final p = peso(i);
      x += cos(tinta[i]) * p;
      y += sin(tinta[i]) * p;
      c += croma[i] * p;
      totale += p;
    }
    return (atan2(y, x), c / totale);
  }

  final (scura, cScura) = picco((i) => croma[i] * (1 - chiaro[i]));
  final (viva, cViva) = picco((i) => croma[i] * croma[i] * chiaro[i] * chiaro[i]);
  return Tinte(
    fondo: oklch(.145, min(cScura, .045), scura),
    piano: oklch(.255, min(cScura, .06), scura),
    // Senza una vera tinta, come nelle immagini in bianco e nero, resta la luce di SuperExp.
    luce: cViva < .02 ? Tinte.neutre.luce : oklch(.86, (cViva * 1.1).clamp(.05, .12), viva),
  );
}

double _radice(double x) => pow(x, 1 / 3).toDouble();

/// Colore OKLCH, con la tinta in radianti. Se lo schermo non lo sa mostrare, perde saturazione ma non luminosità.
Color oklch(double l, double c, double h) {
  while (true) {
    final a = c * cos(h), b = c * sin(h);
    double cubo(double x) => x * x * x;
    final lung = cubo(l + .3963377774 * a + .2158037573 * b), med = cubo(l - .1055613458 * a - .0638541728 * b), cor = cubo(l - .0894841775 * a - 1.2914855480 * b);
    final rgb = [
      4.0767416621 * lung - 3.3077115913 * med + .2309699292 * cor,
      -1.2684380046 * lung + 2.6097574011 * med - .3413193965 * cor,
      -.0041960863 * lung - .7034186147 * med + 1.7076147010 * cor,
    ];
    if (c < .002 || rgb.every((v) => v > -1e-4 && v < 1.0001)) {
      int byte(double v) {
        final x = v.clamp(0.0, 1.0);
        return ((x <= .0031308 ? x * 12.92 : 1.055 * pow(x, 1 / 2.4) - .055) * 255).round();
      }

      return Color.fromARGB(255, byte(rgb[0]), byte(rgb[1]), byte(rgb[2]));
    }
    c -= .002;
  }
}
