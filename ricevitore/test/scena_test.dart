import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/aspetto/scena.dart';
import 'package:superexp/src/aspetto/tema.dart';

void main() {
  Tinte from(List<List<int>> pixels) => tinteDa(Float64List.fromList([for (final p in pixels) for (final v in p) v.toDouble()]));
  double contrast(Color a, Color b) => (a.computeLuminance() + .05) / (b.computeLuminance() + .05);

  test('la stanza prende le tinte della locandina: scuri nel fondo, vivi nella luce', () {
    final t = from([for (var i = 0; i < 90; i++) [10, 20, 60], for (var i = 0; i < 10; i++) [255, 120, 20]]);
    expect(t.fondo.b, greaterThan(t.fondo.r));
    expect(t.luce.r, greaterThan(t.luce.b));
  });

  test('il testo si legge con qualsiasi locandina', () {
    for (final pixel in [[255, 255, 255], [0, 0, 0], [255, 0, 0], [0, 255, 0], [0, 0, 255], [255, 255, 0], [128, 128, 128]]) {
      final t = from([for (var i = 0; i < 20; i++) pixel]);
      expect(contrast(Tema.testo, t.fondo), greaterThan(12), reason: '$pixel');
      expect(contrast(Tema.testo, t.piano), greaterThan(9), reason: '$pixel');
      expect(contrast(t.luce, t.fondo), greaterThan(8), reason: '$pixel');
    }
  });

  test('una locandina in bianco e nero lascia la luce di SuperExp', () => expect(from([for (var i = 0; i < 20; i++) [i * 12, i * 12, i * 12]]).luce, Tinte.neutre.luce));

  testWidgets('la scheda proietta la copertina, la Home lo sfondo; se una manca si usa l\'altra', (tester) async {
    await tester.runAsync(() async {
      final cartella = await Directory.systemTemp.createTemp('scena');
      addTearDown(() => cartella.delete(recursive: true));
      Future<File> image(String name, Color color, int w, int h) async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(color, BlendMode.src);
        final png = await (await recorder.endRecording().toImage(w, h)).toByteData(format: ui.ImageByteFormat.png);
        return File('${cartella.path}/$name.png').writeAsBytes(png!.buffer.asUint8List());
      }

      final cover = await image('copertina', const Color(0xFFFF0000), 300, 450), hero = await image('sfondo', const Color(0xFF0000FF), 1920, 620);
      // Un punto a destra, dove l'immagine si vede piena.
      Future<bool> showsCover(File? copertina, File? sfondo, Proiezione proiezione) async {
        final data = (await (await Scena.di(copertina, sfondo, proiezione)).immagine!.toByteData())!;
        final at = (300 * 1920 + 1700) * 4;
        return data.getUint8(at) > data.getUint8(at + 2);
      }

      expect(await showsCover(cover, hero, Proiezione.copertina), isTrue);
      expect(await showsCover(cover, hero, Proiezione.sfondo), isFalse);
      expect(await showsCover(null, hero, Proiezione.copertina), isFalse);
      expect(await showsCover(cover, null, Proiezione.sfondo), isTrue);
    });
  });
}
