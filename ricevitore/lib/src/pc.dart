import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'abbinamento.dart';
import 'modello.dart';

/// PC trovato sulla rete. Non è ancora fidato: lo diventa con l'abbinamento.
class FoundPc {
  const FoundPc(this.address, this.port, this.name);
  final String address, name;
  final int port;
}

/// PC abbinato. L'impronta del certificato e il token arrivano dall'abbinamento.
class PairedPc {
  const PairedPc({required this.address, required this.port, required this.name, required this.fingerprint, required this.token});
  final String address, name, fingerprint, token;
  final int port;

  PairedPc at(String address, int port) => PairedPc(address: address, port: port, name: name, fingerprint: fingerprint, token: token);

  factory PairedPc.fromJson(Map<String, dynamic> j) => PairedPc(
      address: j['address'] as String, port: j['port'] as int, name: j['name'] as String,
      fingerprint: j['fingerprint'] as String, token: j['token'] as String);

  Map<String, dynamic> toJson() => {'address': address, 'port': port, 'name': name, 'fingerprint': fingerprint, 'token': token};
}

/// Il PC ha risposto con un errore che si può spiegare a chi gioca.
class PcProblem implements Exception {
  const PcProblem(this.code, this.message);
  final String code, message;
  bool get notPaired => code == 'unauthorized';
  @override
  String toString() => message;
}

/// Le regolazioni che valgono sul PC e non dentro Moonlight. Null lascia la scelta di Apollo.
class PcTuning {
  const PcTuning({this.lossProtection, this.encoder});
  final int? lossProtection;
  final String? encoder;
  Map<String, dynamic> toJson() => {'lossProtection': lossProtection, 'encoder': encoder};
}

const _discoveryPort = 47810, defaultServicePort = 47811;

/// Dove cercare: [all] raggiunge tutta la rete in un colpo, [each] sono gli indirizzi di ogni rete, uno per uno.
typedef SearchPaths = ({Set<String> all, List<List<String>> each});

/// Vero per un indirizzo IPv4 intero di una rete privata.
bool isHomeAddress(String text) =>
    RegExp(r'^(10|192\.168|172\.(1[6-9]|2\d|3[01]))(\.\d{1,3})+$').hasMatch(text) && InternetAddress.tryParse(text)?.type == InternetAddressType.IPv4;

/// Indirizzi da provare a partire da quelli di questo dispositivo. Le reti che non sono di casa si saltano.
SearchPaths searchPaths(Iterable<String> own, {bool common = true}) {
  final home = own.where(isHomeAddress).toSet();
  String net(String a) => a.substring(0, a.lastIndexOf('.'));
  return (
    // Alcune schede non inoltrano il messaggio generale: si aggiunge quello della sottorete più comune.
    all: {'255.255.255.255', '127.0.0.1', for (final a in home) '${net(a)}.255'},
    each: [
      // Con due router in fila il PC può stare nella rete dell'altro: si guarda anche in quelle che i router usano di solito.
      if (home.isNotEmpty) for (final n in {...home.map(net), if (common) ...['192.168.1', '192.168.0']}) [for (var i = 1; i < 255; i++) if (!home.contains('$n.$i')) '$n.$i'],
    ],
  );
}

/// Com'è andata una ricerca: serve a chi non trova il PC, e a chi deve capire perché.
class SearchReport {
  /// Indirizzi di questo dispositivo nella rete di casa.
  List<String> own = const [];

  /// Indirizzi provati uno per uno.
  int asked = 0;

  /// Il sistema vieta all'app di usare la rete locale.
  bool blocked = false;

  /// Qualcuno nella rete ha risposto, anche solo per rifiutare: la rete locale si può usare.
  bool _reached = false;

  /// Quante volte è successo ogni errore.
  final errors = <String, int>{};

  static const _refusals = {111, 10061, 61};

  void failed(String how, Object error) {
    final code = error is SocketException ? error.osError?.errorCode : null;
    // 1 è EPERM: Android risponde così quando manca il permesso per la rete locale.
    if (code == 1) blocked = true;
    if (_refusals.contains(code)) _reached = true;
    final what = switch (code) {
      1 || 13 => 'vietato dal sistema',
      _ when _refusals.contains(code) => 'rifiutato',
      101 || 113 || 10051 || 10065 => 'irraggiungibile',
      110 || 10060 || 60 => 'nessuna risposta',
      null when error is SocketException || error is TimeoutException => 'nessuna risposta',
      null => '${error.runtimeType}',
      _ => 'errore $code',
    };
    errors.update('$how: $what', (n) => n + 1, ifAbsent: () => 1);
  }

  /// Che cosa può fare chi gioca, quando la causa è chiara.
  String? get advice => blocked && !_reached
      ? 'Android non lascia usare la rete di casa a SuperExp. Nelle impostazioni del telefono apri App, SuperExp, Autorizzazioni e consenti Dispositivi nelle vicinanze.'
      : own.isEmpty ? 'Questo dispositivo non è collegato alla rete di casa. Accendi il Wi-Fi e riprova.' : null;

  /// Una riga da leggere a chi aiuta.
  String get details => [
        own.isEmpty ? 'nessun indirizzo di casa' : 'questo dispositivo ${own.join(' e ')}',
        '$asked indirizzi provati',
        for (final e in errors.entries) e.value == 1 ? e.key : '${e.key} (${e.value})',
      ].join(', ');
}

/// Cerca i PC con SuperExp sulla rete di casa. Molti router non passano dal Wi-Fi al cavo i messaggi per tutti:
/// se nessuno risponde e [everywhere] è vero, chiede a ogni indirizzo della rete, uno per uno, e bussa anche alla porta del servizio.
Future<List<FoundPc>> findPcs({
  Duration wait = const Duration(seconds: 2),
  bool everywhere = true,
  bool common = true,
  int port = _discoveryPort,
  int servicePort = defaultServicePort,
  SearchPaths? paths,
  SearchReport? report,
}) async {
  final log = report ?? SearchReport();
  final own = [for (final card in await NetworkInterface.list(type: InternetAddressType.IPv4)) for (final a in card.addresses) a.address];
  log.own = [...own.where(isHomeAddress)];
  final (:all, :each) = paths ?? searchPaths(own, common: common);
  final found = <String, FoundPc>{}, open = <RawDatagramSocket>[];

  Future<void> ask(String how, Iterable<List<String>> groups) async {
    // Un collegamento per gruppo: se il sistema rifiuta un invio Dart chiude tutto il collegamento, e gli altri devono continuare.
    final sockets = [for (final group in groups) (await _listen(found, (e) => log.failed(how, e)), group)];
    open.addAll([for (final (socket, _) in sockets) socket]);
    for (var i = 0; i < 2; i++) {
      for (final (socket, group) in sockets) {
        for (final (n, address) in group.indexed) {
          socket.send(_question, InternetAddress(address), port);
          if (n % 16 == 15) await Future<void>.delayed(const Duration(milliseconds: 5)); // senza intasare il Wi-Fi
        }
      }
      await Future<void>.delayed(wait ~/ 2);
    }
  }

  try {
    await ask('messaggio per tutti', [for (final a in all) [a]]);
    if (found.isEmpty && everywhere) {
      final home = each.firstOrNull ?? const <String>[], others = [for (final net in each.skip(1)) ...net];
      log.asked = home.length + others.length;
      Future<void> knock() async {
        // Due giri nella propria rete: all'avvio dell'app, o con il Wi-Fi che si sveglia, il primo può andare a vuoto.
        for (final (hosts, log) in [(home, SearchReport()), (home, log), (others, log)]) {
          if (found.isEmpty) await _knock(hosts, servicePort, wait * .75, found, log);
        }
      }

      await Future.wait([ask('messaggio diretto', each), knock()]);
    }
  } finally {
    for (final socket in open) {
      socket.close();
    }
  }
  return [...found.values];
}

final _question = utf8.encode('superexp?1');

/// Un collegamento che mette in [found] i PC che rispondono.
Future<RawDatagramSocket> _listen(Map<String, FoundPc> found, void Function(Object error) onError) async {
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  socket.broadcastEnabled = true;
  socket.listen((event) {
    final packet = event == RawSocketEvent.read ? socket.receive() : null;
    if (packet == null) return;
    try {
      if (jsonDecode(utf8.decode(packet.data)) case {'app': 'superexp', 'port': final int port, 'name': final String name}) {
        found.putIfAbsent(name, () => FoundPc(packet.address.address, port, name));
      }
    } on FormatException {
      // Un altro programma sulla stessa porta: si ignora.
    }
  }, onError: onError); // invio rifiutato: questa strada non c'è, restano le altre
  return socket;
}

/// Quanti indirizzi insieme. Su Android simulato con 190 la rete non risponde più a nessuno, con 64 il PC risponde in meno di un secondo.
const _together = 64;

/// Bussa alla porta del servizio di ogni indirizzo, finché un PC risponde.
Future<void> _knock(List<String> hosts, int port, Duration patience, Map<String, FoundPc> found, SearchReport log) async {
  final queue = hosts.iterator;
  var greeting = Future<void>.value();
  Future<void> visit() async {
    while (true) {
      await greeting; // a porta aperta si smette di bussare: le altre richieste rallenterebbero la presentazione
      if (found.isNotEmpty || !queue.moveNext()) return;
      final address = queue.current;
      try {
        (await Socket.connect(address, port, timeout: patience)).destroy();
        final pc = greet(address, port: port);
        greeting = pc.then((_) {}, onError: (_) {});
        if (await pc case final pc?) found.putIfAbsent(pc.name, () => pc);
      } on Exception catch (e) {
        log.failed('porta del servizio', e);
      }
    }
  }

  await Future.wait([for (var i = 0; i < min(_together, hosts.length); i++) visit()]);
}

/// Il PC a questo indirizzo, oppure null se lì risponde un altro programma.
Future<FoundPc?> greet(String address, {int port = defaultServicePort}) async {
  final client = PcClient(address, port, patience: const Duration(seconds: 10));
  try {
    return switch (await client._send('GET', '/v1/health')) {
      {'app': 'superexp', 'name': final String name} => FoundPc(address, port, name),
      {'app': 'superexp'} => FoundPc(address, port, 'PC'), // un trasmettitore di prima non dice il nome
      _ => null,
    };
  } on FormatException {
    return null;
  } on PcProblem {
    return null;
  } finally {
    client.close();
  }
}

class PcClient {
  PcClient(this.address, this.port, {this._fingerprint, this.token, Duration patience = const Duration(seconds: 3)}) {
    _http = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = patience
      ..badCertificateCallback = _check;
  }

  factory PcClient.of(PairedPc pc) => PcClient(pc.address, pc.port, fingerprint: pc.fingerprint, token: pc.token);

  final String address;
  final int port;
  final String? token;
  String? _fingerprint;
  late final HttpClient _http;

  void close() => _http.close(force: true);

  // Durante l'abbinamento si fissa il primo certificato visto: è quello che entra nel codice da confrontare.
  bool _check(X509Certificate certificate, String host, int port) {
    final seen = sha256.convert(certificate.der).toString();
    return (_fingerprint ??= seen) == seen;
  }

  /// Avvia l'abbinamento. [onCode] riceve il codice da mostrare; il risultato arriva dopo la conferma sul PC.
  Future<PairedPc> pair(String deviceName, String pcName, void Function(String code) onCode) async {
    final random = Random.secure();
    final nonce = [for (var i = 0; i < 32; i++) random.nextInt(256)];
    final start = await _post('/v1/pair/start', {'name': deviceName, 'commitment': base64Encode(sha256.convert(nonce).bytes)});
    final id = start!['id'] as String;
    await _post('/v1/pair/reveal', {'id': id, 'nonce': base64Encode(nonce)});
    final seen = [for (var i = 0; i < 64; i += 2) int.parse(_fingerprint!.substring(i, i + 2), radix: 16)];
    onCode(pairingCode(seen, nonce, base64Decode(start['nonce'] as String)));
    while (true) {
      final reply = await _post('/v1/pair/collect', {'id': id});
      if (reply != null) {
        return PairedPc(address: address, port: port, name: pcName, fingerprint: _fingerprint!, token: reply['token'] as String);
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  /// Libreria aggiornata, oppure null se non è cambiata dalla [revision].
  Future<(String, List<Game>)?> sync(String? revision) async {
    final j = (await _post('/v1/library/sync', {'revision': revision}))!;
    final games = j['games'] as List?;
    return games == null ? null : (j['revision'] as String, [for (final g in games) Game.fromJson(g as Map<String, dynamic>)]);
  }

  Future<String?> runningGame() async => (await _send('GET', '/v1/status'))!['running'] as String?;

  /// Con un launcher, [page] è il gioco di cui aprire la pagina.
  Future<void> launch(String id, {String? page}) => _post('/v1/launch', {'id': id, 'game': ?page});

  Future<List<Launcher>> launchers() => _ifKnown(const [], () async {
        final list = (await _send('GET', '/v1/launchers'))!['launchers'] as List;
        return [for (final l in list) Launcher.fromJson(l as Map<String, dynamic>)];
      });

  /// I giochi che si possono installare, oppure null se non sono cambiati dalla [revision].
  Future<(String, List<StoreGame>)?> store(String? revision) => _ifKnown(null, () async {
        final j = (await _post('/v1/store/sync', {'revision': revision}))!;
        final games = j['games'] as List?;
        return games == null ? null : (j['revision'] as String, [for (final g in games) StoreGame.fromJson(g as Map<String, dynamic>)]);
      });

  // Un trasmettitore di prima non conosce queste domande e risponde senza spiegazioni.
  Future<T> _ifKnown<T>(T otherwise, Future<T> Function() ask) async {
    try {
      return await ask();
    } on PcProblem catch (e) {
      if (e.code != 'host_error') rethrow;
      return otherwise;
    }
  }

  Future<List<int>?> storeCover(String name) async {
    final reply = await _open('GET', '/v1/store/artwork/$name', null);
    final bytes = [for (final part in await reply.toList()) ...part];
    return reply.statusCode == 200 ? bytes : null;
  }

  /// Comincia a disinstallare. Quando è finito il gioco sparisce dalla libreria.
  Future<void> uninstall(String gameId) => _command('/v1/uninstall', {'id': gameId});

  /// Chiude il gioco aperto. Il PC risponde subito: quando è chiuso davvero lo dice [runningGame].
  Future<void> quitGame(String gameId) => _command('/v1/close', {'id': gameId});

  Future<void> sleep() => _command('/v1/sleep', const {});

  /// Consegna al PC il codice con cui Moonlight si sta abbinando ad Apollo. Falso se Apollo non lo sta ancora aspettando.
  Future<bool> deliverPin(String pin) async => (await _newer(() => _exchange('POST', '/v1/stream/pair', {'pin': pin}))).$1 == 204;

  Future<void> health() => _send('GET', '/v1/health');

  /// Permesso per far partire una prova della rete a [mbps].
  Future<List<int>> probeTicket(int mbps) async => base64Decode((await _command('/v1/network/probe', {'mbps': mbps}))!['ticket'] as String);

  /// Il PC può cambiare le impostazioni di Apollo. Falso se va ancora preparato.
  Future<bool> canTune() async => (await _newer(() => _send('GET', '/v1/stream/tuning')))!['prepared'] as bool;

  /// Applica le regolazioni che valgono sul PC. Se qualcosa cambia Apollo riparte, e serve qualche secondo.
  Future<void> tune(PcTuning tuning) => _command('/v1/stream/tuning', tuning.toJson(), wait: const Duration(seconds: 45));

  // Un trasmettitore di prima non conosce questi comandi e risponde senza spiegazioni.
  Future<Map<String, dynamic>?> _command(String path, Object body, {Duration? wait}) => _newer(() => _send('POST', path, body, wait));

  Future<T> _newer<T>(Future<T> Function() ask) async {
    try {
      return await ask();
    } on PcProblem catch (e) {
      if (e.code != 'host_error') rethrow;
      throw const PcProblem('old_host', 'Per farlo da qui serve la versione nuova di SuperExp anche sul PC.');
    }
  }

  Future<List<int>?> image(String hash) async {
    final reply = await _open('GET', '/v1/artwork/$hash', null);
    final bytes = [for (final part in await reply.toList()) ...part];
    return reply.statusCode == 200 && sha256.convert(bytes).toString() == hash ? bytes : null;
  }

  Future<Map<String, dynamic>?> _post(String path, Object body) => _send('POST', path, body);

  Future<Map<String, dynamic>?> _send(String method, String path, [Object? body, Duration? wait]) async => (await _exchange(method, path, body, wait)).$2;

  Future<(int, Map<String, dynamic>?)> _exchange(String method, String path, [Object? body, Duration? wait]) async {
    final reply = await _open(method, path, body, wait);
    final text = await utf8.decodeStream(reply);
    final json = text.isEmpty ? null : jsonDecode(text) as Map<String, dynamic>;
    if (reply.statusCode >= 400) {
      throw PcProblem(json?['code'] as String? ?? 'host_error', json?['message'] as String? ?? 'Il PC ha risposto con un errore.');
    }
    return (reply.statusCode, json);
  }

  Future<HttpClientResponse> _open(String method, String path, Object? body, [Duration? wait]) async {
    final request = await _http.openUrl(method, Uri(scheme: 'https', host: address, port: port, path: path));
    if (token != null) request.headers.set('Authorization', 'Bearer $token');
    if (body != null) {
      final bytes = utf8.encode(jsonEncode(body));
      request.headers.contentType = ContentType.json;
      request.contentLength = bytes.length;
      request.add(bytes);
    }
    return request.close().timeout(wait ?? const Duration(seconds: 10));
  }
}
