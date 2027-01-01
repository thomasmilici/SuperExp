@TestOn('linux')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/moonlight.dart';

/// Con il Moonlight finto di test/finto: qui si prova solo come SuperExp lo usa.
void main() {
  late Directory folder;
  late Command moonlight;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('superexp');
    moonlight = ('env', ['MOONLIGHT_FINTO=${folder.path}', 'sh', 'test/finto/moonlight']);
  });
  tearDown(() => folder.deleteSync(recursive: true));

  test('si abbina con un codice di quattro cifre, riprovando finché il PC non è pronto', () async {
    final pins = <String>[];
    expect(await isLinked(moonlight, '10.0.0.2'), isFalse);
    expect(await linkMoonlight(moonlight, '10.0.0.2', (pin) async => (pins..add(pin)).length == 3), isTrue);
    expect(pins.toSet().single, matches(RegExp(r'^\d{4}$')));
    expect(File('${folder.path}/codice').readAsStringSync().trim(), pins.first);
    expect(await isLinked(moonlight, '10.0.0.2'), isTrue);
  });

  test('se il PC non accetta mai il codice si smette', () async {
    expect(await linkMoonlight(moonlight, '10.0.0.2', (_) async => false, limit: const Duration(seconds: 1)), isFalse);
  });

  test('alla fine non resta aperto nessun Moonlight', () async {
    await linkMoonlight(moonlight, '10.0.0.2', (_) async => false, limit: Duration.zero);
    await expectLater(linkMoonlight(moonlight, '10.0.0.2', (_) => throw const FormatException('PC spento')), throwsFormatException);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final open = await Process.run('pgrep', ['-f', folder.path]);
    expect(open.stdout, isEmpty);
  });

  test('un programma che non c\'è vale come non abbinato', () async {
    expect(await isLinked(('moonlight-inesistente', const []), '10.0.0.2'), isFalse);
  });
}
