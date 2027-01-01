import 'dart:async';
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
      findPcs(wait: const Duration(milliseconds: 400), port: pc.port, servicePort: 9, paths: paths, everywhere: everywhere);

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
    expect(paths.each.map((n) => n.length), [253, 253, 254], reason: 'le due reti di questo dispositivo, poi 192.168.0');
    expect(paths.each.first, allOf(contains('192.168.1.1'), contains('192.168.1.254'), isNot(contains('192.168.1.20')), isNot(contains('192.168.1.255'))));
  });

  // Con due router in fila il telefono sta in una rete e il PC nell'altra, raggiungibile ma invisibile ai messaggi per tutti.
  test('si cerca anche nelle reti di casa più comuni', () {
    final paths = searchPaths(['192.168.4.20']);
    expect(paths.all, {'255.255.255.255', '127.0.0.1', '192.168.4.255'});
    expect(paths.each.map((n) => n.first), ['192.168.4.1', '192.168.1.1', '192.168.0.1']);
    expect(searchPaths(['192.168.4.20'], common: false).each.single.first, '192.168.4.1', reason: 'chi ha già il suo PC guarda solo nella propria rete');
    expect(searchPaths(['8.8.8.8']).each, isEmpty, reason: 'fuori casa non si bussa a nessuno');
  });

  group('via TCP', () {
    late HttpServer service;
    var body = '{"app":"superexp","protocol":1,"name":"PC di prova"}';
    late Directory folder;
    // Il certificato si crea al momento: nel repository non stanno chiavi, nemmeno di prova.
    setUpAll(() async {
      folder = Directory.systemTemp.createTempSync();
      final made = await Process.run('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2', '-subj', '/CN=SuperExp', '-keyout', '${folder.path}/chiave', '-out', '${folder.path}/certificato']);
      expect(made.exitCode, 0, reason: '${made.stderr}');
    });
    tearDownAll(() => folder.deleteSync(recursive: true));
    setUp(() async {
      final keys = SecurityContext()
        ..useCertificateChain('${folder.path}/certificato')
        ..usePrivateKey('${folder.path}/chiave');
      service = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, keys);
      service.listen((r) => r.response
        ..write(r.uri.path == '/v1/health' ? body : '')
        ..close());
      pc.close(); // nessuna risposta ai messaggi della ricerca
    });
    tearDown(() => service.close(force: true));

    Future<List<FoundPc>> search(List<String> hosts, [SearchReport? report]) => findPcs(
        wait: const Duration(milliseconds: 400), port: 9, servicePort: service.port, paths: (all: const {}, each: [hosts]), report: report);

    /// Una porta davanti al servizio, che tratta ogni collegamento come decide [first].
    Future<int> door(Future<bool> Function(int n) first) async {
      final door = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(door.close);
      var n = 0;
      door.listen((client) async {
        final queue = StreamController<List<int>>();
        client.listen(queue.add, onDone: queue.close, onError: (_) => queue.close());
        if (!await first(n++)) return client.destroy();
        final pc = await Socket.connect('127.0.0.1', service.port);
        queue.stream.listen(pc.add, onDone: pc.destroy);
        pc.listen(client.add, onDone: client.destroy, onError: (_) => client.destroy());
      });
      return door.port;
    }

    Future<List<FoundPc>> through(int port) =>
        findPcs(wait: const Duration(milliseconds: 400), port: 9, servicePort: port, paths: (all: const {}, each: [['127.0.0.1']]));

    // Visti su Android simulato: mentre si bussa a centinaia di indirizzi la presentazione cifrata può richiedere secondi,
    // e all'avvio dell'app il primo giro può non avere risposta neanche dal PC.
    test('un PC che apre la porta ma tarda a presentarsi si trova lo stesso', () async {
      final slow = await door((_) => Future.delayed(const Duration(milliseconds: 3500), () => true));
      expect((await through(slow)).single.name, 'PC di prova');
    });

    test('se il primo giro va a vuoto, nella propria rete se ne fa un altro', () async {
      final shy = await door((n) async => n >= 2); // un giro sono due collegamenti: la porta e la presentazione
      expect((await through(shy)).single.name, 'PC di prova');
    });

    test('se i messaggi della ricerca non passano, il PC si trova dalla porta del servizio', () async {
      final found = (await search(['127.0.0.2', '127.0.0.1'])).single;
      expect((found.address, found.port, found.name), ('127.0.0.1', service.port, 'PC di prova'));
    });

    test('un altro programma sulla stessa porta non è il PC', () async {
      body = '{"app":"altro"}';
      expect(await search(['127.0.0.1']), isEmpty);
      body = '<html>';
      expect(await search(['127.0.0.1']), isEmpty);
    });

    test('un trasmettitore di prima non dice il nome e si trova lo stesso', () async {
      body = '{"app":"superexp","protocol":1}';
      expect((await search(['127.0.0.1'])).single.name, 'PC');
    });
  });

  test('il resoconto dice dove si è cercato e con quali errori', () async {
    final report = SearchReport();
    pc.close();
    await findPcs(wait: const Duration(milliseconds: 200), port: 9, servicePort: 9, paths: (all: {'::1'}, each: [['127.0.0.1', '127.0.0.2']]), report: report);
    expect(report.asked, 2);
    expect(report.errors, isNotEmpty);
    expect(report.details, allOf(contains('2 indirizzi'), contains('rifiutato')));
  });

  test('senza rete di casa il resoconto lo dice', () {
    expect((SearchReport()..own = const []).advice, contains('Wi-Fi'));
    expect((SearchReport()..own = const ['192.168.1.20']).advice, isNull);
    expect((SearchReport()..own = const ['192.168.1.20']..blocked = true).advice, contains('Dispositivi nelle vicinanze'));
  });

  SocketException refused(int code) => SocketException('', osError: OSError('', code));

  test('se un apparecchio della rete ha risposto, non si dà la colpa ai permessi', () {
    final report = SearchReport()
      ..own = const ['192.168.1.20']
      ..failed('messaggio per tutti', refused(1));
    expect(report.advice, contains('Dispositivi nelle vicinanze'));
    report.failed('porta del servizio', refused(111));
    expect(report.advice, isNull);
  });

  test('il tempo scaduto si dice a parole', () {
    expect((SearchReport()..failed('porta del servizio', refused(110))).details, contains('porta del servizio: nessuna risposta'));
  });

  test('si accetta solo un indirizzo della rete di casa', () {
    for (final good in ['192.168.1.62', '10.0.0.5', '172.16.4.4']) {
      expect(isHomeAddress(good), isTrue, reason: good);
    }
    for (final bad in ['', '192.168.1', '192.168.1.', '192.168.1.300', '8.8.8.8', 'pc.esempio.it', '192.168.1.1/x']) {
      expect(isHomeAddress(bad), isFalse, reason: bad);
    }
  });
}
