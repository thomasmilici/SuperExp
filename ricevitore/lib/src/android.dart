import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'pc.dart';
import 'rete.dart';
import 'streaming.dart';

const _system = MethodChannel('superexp/android');

/// Nome del dispositivo scelto da chi lo usa, oppure il modello. Su Android il nome di rete è sempre "localhost".
Future<String> androidDeviceName() async => await _system.invokeMethod<String>('deviceName') ?? 'Android';

/// Chiede ad Android di installare [apk]. La conferma spetta a chi usa il dispositivo.
Future<bool> androidInstall(String apk) async => await _system.invokeMethod<bool>('install', apk) ?? false;

/// Su Android Moonlight è un'altra app: SuperExp la apre sulla voce giusta e riprende quando torna davanti.
/// Risoluzione, banda e comandi a schermo li decide Moonlight con le sue impostazioni: dall'esterno non si possono passare.
class MoonlightAndroid extends Moonlight {
  MoonlightAndroid({this.apolloPort = 47989});
  final int apolloPort;

  @override
  bool get takesOptions => false;

  Future<bool> installed() async => await _system.invokeMethod<String>('moonlight') != null;
  Future<void> open() => _system.invokeMethod('openMoonlight');

  /// Apre la pagina da cui installarlo.
  Future<void> install() => _system.invokeMethod('getMoonlight');

  @override
  Future<void> check(PairedPc pc) async {
    if (!await installed()) throw const StreamProblem('Moonlight non è installato su questo dispositivo.', setup: true);
    await _ask(pc);
  }

  @override
  Future<SessionStats?> watch(PairedPc pc, StreamSettings settings, Screen screen, Network network) async {
    final (name, id) = await _ask(pc);
    final opened = await _system.invokeMethod<bool>('stream', {'uuid': id, 'pc': name, 'app': 'SuperExp'});
    if (opened != true) throw const StreamProblem('Moonlight non si apre. Prova ad aggiornarlo.', setup: true);
    return null;
  }

  /// Nome e identificativo con cui Moonlight conosce il PC. Apollo li dice a chiunque sulla rete di casa.
  Future<(String, String?)> _ask(PairedPc pc) async {
    final web = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final request = await web.getUrl(Uri(scheme: 'http', host: pc.address, port: apolloPort, path: '/serverinfo'));
      final reply = await request.close().timeout(const Duration(seconds: 5));
      final text = await utf8.decodeStream(reply).timeout(const Duration(seconds: 5));
      return (_read(text, 'hostname') ?? pc.name, _read(text, 'uniqueid'));
    } on Exception {
      throw const StreamProblem('Apollo non risponde. Sul PC apri SuperExp e controlla che la trasmissione sia attiva.');
    } finally {
      web.close(force: true);
    }
  }

  static String? _read(String xml, String tag) => RegExp('<$tag>([^<]+)</$tag>')
      .firstMatch(xml)
      ?.group(1)
      ?.replaceAllMapped(RegExp('&(lt|gt|quot|apos|amp);'), (m) => const {'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'amp': '&'}[m[1]]!);
}
