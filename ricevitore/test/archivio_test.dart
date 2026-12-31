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
}
