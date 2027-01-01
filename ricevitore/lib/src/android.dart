import 'dart:convert';
import 'dart:io';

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

/// Su Android Moonlight è un'altra app: SuperExp la apre sulla voce giusta e riprende quando torna davanti.
/// Risoluzione, banda e comandi a schermo li decide Moonlight con le sue impostazioni: dall'esterno non si possono passare.
class MoonlightAndroid extends Moonlight {
  MoonlightAndroid({this.apolloPort = 47989, this.packages = _official, this.sum = _officialSum, this.folder = getTemporaryDirectory});
  final int apolloPort;

  @override
  bool get takesOptions => false;

  /// Moonlight 12.2 compilato e firmato da F-Droid: un solo file per tutti i processori, a un indirizzo che non cambia.
  /// Quando esce una versione nuova il file passa nell'archivio. L'impronta scritta qui esclude qualsiasi altro file.
  static const _official = ['https://f-droid.org/repo/com.limelight_315.apk', 'https://f-droid.org/archive/com.limelight_315.apk'];
  static const _officialSum = 'f8b3312f9ab09df0d882564ffc84aa39f65f4b406ae73f7f595e3debe2963f48';

  final List<String> packages;
  final String sum;
  final Future<Directory> Function() folder;

  Future<bool> installed() async => await _system.invokeMethod<String>('moonlight') != null;
  Future<void> open() => _system.invokeMethod('openMoonlight');

  /// Lo scarica e chiede ad Android di installarlo. Se non ci riesce apre la pagina del negozio e risponde falso.
  Future<bool> install() async {
    for (final address in packages) {
      if (await androidFetchAndInstall(address, sum, folder: folder)) return true;
    }
    await _system.invokeMethod('getMoonlight');
    return false;
  }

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
