import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/pc.dart';

void main() {
  late RawDatagramSocket pc;
  late List<String> questions;
  setUp(() async {
    questions = [];
    pc = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    pc.listen((event) {
      final packet = event == RawSocketEvent.read ? pc.receive() : null;
      if (packet == null) return;
      questions.add(utf8.decode(packet.data));
      pc.send(utf8.encode('{"app":"superexp","port":47811,"name":"PC di prova"}'), packet.address, packet.port);
    });
  });
  tearDown(() => pc.close());

  Future<List<FoundPc>> search(SearchPaths paths, {bool everywhere = true}) =>
      findPcs(wait: const Duration(milliseconds: 400), port: pc.port, paths: paths, everywhere: everywhere);

  // Un indirizzo IPv6 da un collegamento IPv4 fa fallire l'invio, come 255.255.255.255 su certi telefoni.
  test('un invio rifiutato dal sistema non ferma gli altri', () async {
    final found = await search((all: {'::1', '127.0.0.1'}, each: const []));
    expect(found.map((f) => f.name), ['PC di prova']);
    expect(questions, contains('superexp?1'));
  });

  test('se il router non passa i messaggi generali, il PC si trova un indirizzo alla volta', () async {
    final paths = (all: {'::1'}, each: [['::1'], ['127.0.0.1']]);
    expect(await search(paths, everywhere: false), isEmpty);
    expect((await search(paths)).single.address, '127.0.0.1');
  });

  test('se il PC risponde subito non si disturbano gli altri dispositivi', () async {
    await search((all: {'127.0.0.1'}, each: [['127.0.0.1']]));
    expect(questions, hasLength(2), reason: 'solo i due giri del messaggio generale');
  });

  test('gli indirizzi da provare sono quelli della rete di casa, senza il proprio', () {
    final paths = searchPaths(['192.168.1.20', '127.0.0.1', '100.70.1.2', '172.20.3.4']);
    expect(paths.all, {'255.255.255.255', '127.0.0.1', '192.168.1.255', '172.20.3.255'});
    expect(paths.each.map((n) => n.length), [253, 253]);
    expect(paths.each.first, allOf(contains('192.168.1.1'), contains('192.168.1.254'), isNot(contains('192.168.1.20')), isNot(contains('192.168.1.255'))));
  });
}
