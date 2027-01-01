import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'pc.dart';
import 'rete.dart';
import 'streaming.dart';

const _system = MethodChannel('superexp/android');

/// Nome del dispositivo scelto da chi lo usa, oppure il modello. Su Android il nome di rete è sempre "localhost".
Future<String> androidDeviceName() async => await _system.invokeMethod<String>('deviceName') ?? 'Android';

/// Chiede ad Android di installare [apk]. La conferma spetta a chi usa il dispositivo.
Future<bool> androidInstall(String apk) async => await _system.invokeMethod<bool>('install', apk) ?? false;

/// Scarica un pacchetto, ne controlla l'impronta e chiede ad Android di installarlo.
Future<bool> androidFetchAndInstall(String address, String sum, {Future<Directory> Function() folder = getTemporaryDirectory}) async {
  final web = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final reply = await (await web.getUrl(Uri.parse(address))).close().timeout(const Duration(seconds: 15));
    if (reply.statusCode != 200) return false;
    final home = Directory(p.join((await folder()).path, 'aggiornamento'));
    if (home.existsSync()) home.deleteSync(recursive: true);
    home.createSync();
    final apk = File(p.join(home.path, p.basename(Uri.parse(address).path)));
    await reply.timeout(const Duration(seconds: 30)).pipe(apk.openWrite());
    return '${await sha256.bind(apk.openRead()).first}' == sum && await androidInstall(apk.path);
  } on Exception {
    return false;
  } finally {
    web.close(force: true);
  }
}

/// Su Android il motore di Moonlight sta dentro SuperExp (android/motore): si abbina da sé e riceve da qui tutte le regolazioni.
class MoonlightAndroid extends Moonlight {
  MoonlightAndroid({this.deliver = _deliver, this.pause = const Duration(milliseconds: 700)});

  /// Consegna al PC il codice dell'abbinamento. Risponde falso finché Apollo non lo sta aspettando.
  final Future<bool> Function(PairedPc pc, String pin) deliver;
  final Duration pause;

  static const _port = 47989;

  @override
  bool get onComputer => false;

  Future<void>? _checking;

  // Come sui computer: il controllo dopo l'abbinamento e quello del primo gioco sono lo stesso.
  @override
  Future<void> check(PairedPc pc) => _checking ??= _check(pc).whenComplete(() => _checking = null);

  Future<void> _check(PairedPc pc) async {
    if (await _ask<bool>('linked', pc) != true) await _link(pc);
  }

  /// Il codice lo sceglie SuperExp: una copia va ad Apollo con il motore, l'altra passa dal PC sul canale già cifrato.
  Future<void> _link(PairedPc pc) async {
    final pin = Random.secure().nextInt(10000).toString().padLeft(4, '0');
    var waiting = true;
    final linked = _ask<bool>('link', pc, {'pin': pin}).whenComplete(() => waiting = false);
    linked.ignore(); // se il PC rifiuta prima, il suo motivo è quello da mostrare
    final until = DateTime.now().add(const Duration(seconds: 40));
    while (waiting && !await deliver(pc, pin) && DateTime.now().isBefore(until)) {
      await Future<void>.delayed(pause);
    }
    final done = await linked.timeout(const Duration(seconds: 15), onTimeout: () => false);
    if (done != true) throw const StreamProblem('Non sono riuscito ad abbinare questo dispositivo ad Apollo. Riprova tra qualche secondo.');
  }

  @override
  Future<SessionStats?> watch(PairedPc pc, StreamSettings settings, Screen screen, Network network) async {
    final plan = settings.on(screen, network);
    final end = await _ask<Map<Object?, Object?>>('stream', pc, {
      'app': 'SuperExp',
      'width': plan.width, 'height': plan.height, 'fps': plan.fps, 'kbps': plan.kbps,
      'codec': settings.codec.name, 'audio': settings.audio.name, 'hdr': settings.hdr, 'pacing': settings.pacing,
      'smallPackets': settings.smallPackets, 'audioOnPc': settings.audioOnPc, 'swapButtons': settings.swapButtons, 'stats': settings.stats,
    });
    if (end?['problem'] case final String problem) throw StreamProblem(problem);
    return end?['loss'] is double ? SessionStats(loss: end!['loss']! as double, decode: end['decode'] as double?) : null;
  }

  Future<T?> _ask<T>(String question, PairedPc pc, [Map<String, Object> more = const {}]) async {
    try {
      return await _system.invokeMethod<T>(question, {'host': pc.address, 'port': _port, ...more});
    } on PlatformException catch (e) {
      throw StreamProblem(e.code == 'no_entry'
          ? 'Su Apollo manca la voce SuperExp. Sul PC apri SuperExp e scegli "Prepara questo PC".'
          : 'Apollo non risponde. Sul PC apri SuperExp e controlla che la trasmissione sia attiva.');
    }
  }

  static Future<bool> _deliver(PairedPc pc, String pin) async {
    final client = PcClient.of(pc);
    try {
      return await client.deliverPin(pin);
    } finally {
      client.close();
    }
  }
}
