import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/archivio.dart';

void main() {
  test('Le immagini che non servono più si tolgono', () {
    final folder = Directory.systemTemp.createTempSync();
    addTearDown(() => folder.deleteSync(recursive: true));
    final archive = Archive(folder.path)
      ..saveImage('vecchia', [1])
      ..saveImage('nuova', [2])
      ..keepImages({'nuova'});
    expect(archive.image('vecchia').existsSync(), isFalse);
    expect(archive.image('nuova').existsSync(), isTrue);
  });

  test('Le locandine del catalogo stanno a parte', () {
    final folder = Directory.systemTemp.createTempSync();
    addTearDown(() => folder.deleteSync(recursive: true));
    final archive = Archive(folder.path)
      ..saveCover('a', [1])
      ..saveCover('b', [2])
      ..keepImages({})
      ..keepCovers({'a'});
    expect(archive.cover('a').existsSync(), isTrue);
    expect(archive.cover('b').existsSync(), isFalse);
  });
}
