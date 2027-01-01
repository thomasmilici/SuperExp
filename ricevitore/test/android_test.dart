import 'dart:io';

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

  test('il PC vede il nome del telefono, non "localhost"', () async {
    replies['deviceName'] = 'Tablet del salotto';
    expect(await androidDeviceName(), 'Tablet del salotto');
  });
}
