import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/android.dart';
import 'package:superexp/src/pc.dart';
import 'package:superexp/src/rete.dart';
import 'package:superexp/src/streaming.dart';

const _serverInfo = '''<?xml version="1.0" encoding="utf-8"?>
<root status_code="200"><hostname>SALOTTO &amp; CO</hostname><uniqueid>0A1B-22</uniqueid><state>SUNSHINE_SERVER_FREE</state></root>''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null; // qui il PC finto risponde davvero
  const channel = MethodChannel('superexp/android');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final asked = <MethodCall>[];
  Map<String, Object?> replies = {};
  HttpServer? apollo;

  const pc = PairedPc(address: '127.0.0.1', port: 1, name: 'PC', fingerprint: '', token: '');

  setUp(() {
    asked.clear();
    replies = {'moonlight': 'com.limelight', 'stream': true};
    messenger.setMockMethodCallHandler(channel, (call) async {
      asked.add(call);
      return replies[call.method];
    });
  });
  tearDown(() async {
    await apollo?.close(force: true);
    apollo = null;
  });

  Future<MoonlightAndroid> withApollo() async {
    apollo = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    apollo!.listen((r) => (r.response..write(r.uri.path == '/serverinfo' ? _serverInfo : '')).close());
    return MoonlightAndroid(apolloPort: apollo!.port);
  }

  test('senza Moonlight rimanda alla preparazione', () async {
    replies['moonlight'] = null;
    final moonlight = await withApollo();
    await expectLater(moonlight.check(pc), throwsA(isA<StreamProblem>().having((p) => p.setup, 'setup', isTrue)));
  });

  test('se Apollo non risponde lo dice prima di uscire da SuperExp', () async {
    await expectLater(MoonlightAndroid(apolloPort: 1).check(pc), throwsA(isA<StreamProblem>().having((p) => p.setup, 'setup', isFalse)));
    expect(asked.map((c) => c.method), isNot(contains('stream')));
  });

  test('apre la voce SuperExp del PC giusto, con il nome che gli dà Moonlight', () async {
    final moonlight = await withApollo();
    await moonlight.check(pc);
    await moonlight.watch(pc, const StreamSettings(), const Screen(1920, 1080, 60), const Network());
    expect(asked.last.arguments, {'uuid': '0A1B-22', 'pc': 'SALOTTO & CO', 'app': 'SuperExp'});
  });

  test('se Moonlight non si apre lo spiega', () async {
    replies['stream'] = false;
    final moonlight = await withApollo();
    await expectLater(moonlight.watch(pc, const StreamSettings(), const Screen(1920, 1080, 60), const Network()), throwsA(isA<StreamProblem>()));
  });

  group('installare Moonlight', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('superexp'));
    tearDown(() => folder.deleteSync(recursive: true));

    Future<MoonlightAndroid> serving(String body, {String? sum}) async {
      apollo = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      apollo!.listen((r) {
        if (r.uri.path != '/moonlight.apk') r.response.statusCode = 404;
        (r.response..write(body)).close();
      });
      final home = 'http://127.0.0.1:${apollo!.port}';
      return MoonlightAndroid(packages: ['$home/sparito.apk', '$home/moonlight.apk'], sum: sum ?? '${sha256.convert(body.codeUnits)}', folder: () async => folder);
    }

    test('lo scarica da sé, anche se il primo indirizzo non c’è più, e chiede ad Android di installarlo', () async {
      replies['install'] = true;
      final moonlight = await serving('pacchetto');
      expect(await moonlight.install(), isTrue);
      expect(asked.single.method, 'install');
      expect(File(asked.single.arguments as String).readAsStringSync(), 'pacchetto');
    });

    test('un pacchetto diverso da quello atteso non si installa: si apre il negozio', () async {
      final moonlight = await serving('altro', sum: 'a' * 64);
      expect(await moonlight.install(), isFalse);
      expect(asked.map((c) => c.method), ['getMoonlight']);
    });
  });

  test('il PC vede il nome del telefono, non "localhost"', () async {
    replies['deviceName'] = 'Tablet del salotto';
    expect(await androidDeviceName(), 'Tablet del salotto');
  });
}
