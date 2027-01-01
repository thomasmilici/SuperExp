import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'android.dart';

/// Versione di questa copia, scritta quando si crea il pacchetto. Vuota per chi compila da sé.
const appVersion = String.fromEnvironment('VERSIONE');

const _latest = 'https://api.github.com/repos/thomasmilici/SuperExp/releases/latest';

// Letto prima di sostituire i file: dopo, il sistema direbbe dov'è finita la copia vecchia.
final _executable = Platform.resolvedExecutable;

final _version = RegExp(r'^(\d+)\.(\d+)\.(\d+)(-.+)?$');

bool isNewer(String candidate, String current) {
  final a = _version.firstMatch(candidate), b = _version.firstMatch(current);
  if (a == null || b == null) return false;
  for (var i = 1; i <= 3; i++) {
    final difference = int.parse(a[i]!) - int.parse(b[i]!);
    if (difference != 0) return difference > 0;
  }
  return a[4] == null && b[4] != null;
}

String? updateFrom(Map<String, dynamic> release, String current) {
  final tag = release['tag_name'];
  if (tag is! String || !tag.startsWith('v')) return null;
  final version = tag.substring(1);
  return isNewer(version, current) ? version : null;
}

/// Impronta di [file] scritta in un SHA256SUMS.
String? sumFor(String file, String sums) =>
    RegExp('^([0-9a-fA-F]{64}) [ *]${RegExp.escape(file)}\\s*\$', multiLine: true).firstMatch(sums)?.group(1)?.toLowerCase();

/// Chiede a GitHub l'ultima versione pubblicata. Senza rete non succede nulla: si riprova il giorno dopo.
Future<String?> checkUpdate() async {
  if (appVersion.isEmpty) return null;
  final web = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await web.getUrl(Uri.parse(_latest));
    request.headers.set('Accept', 'application/vnd.github+json');
    final reply = await request.close().timeout(const Duration(seconds: 15));
    return updateFrom(jsonDecode(await utf8.decodeStream(reply)) as Map<String, dynamic>, appVersion);
  } on Exception {
    return null;
  } finally {
    web.close(force: true);
  }
}

/// Lo stesso script dell'installazione, contenuto nel pacchetto: scarica, controlla l'impronta e sostituisce.
///
/// Su Android non c'è uno script: si scarica il pacchetto e lo installa il sistema, che chiede conferma e riapre SuperExp.
Future<bool> installUpdate(String version) async {
  if (Platform.isAndroid) return _installOnAndroid(version);
  final folder = p.dirname(_executable);
  try {
    final result = Platform.isWindows
        ? await Process.run('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', p.join(folder, 'installa.ps1')])
        : await Process.run('bash', [p.join(folder, 'installa.sh')]);
    return result.exitCode == 0;
  } on ProcessException {
    return false;
  }
}

const androidPackage = 'superexp-ricevitore-android.apk';

Future<bool> _installOnAndroid(String version) async {
  final web = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  Future<HttpClientResponse> get(String file) async {
    final request = await web.getUrl(Uri.parse('https://github.com/thomasmilici/SuperExp/releases/download/v$version/$file'));
    final reply = await request.close().timeout(const Duration(seconds: 15));
    return reply.statusCode == 200 ? reply : throw HttpException('$file: ${reply.statusCode}');
  }

  try {
    final expected = sumFor(androidPackage, await utf8.decodeStream(await get('SHA256SUMS')));
    if (expected == null) return false;
    final folder = Directory(p.join((await getTemporaryDirectory()).path, 'aggiornamento'));
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    folder.createSync();
    final apk = File(p.join(folder.path, androidPackage));
    await (await get(androidPackage)).timeout(const Duration(seconds: 30)).pipe(apk.openWrite());
    if ('${await sha256.bind(apk.openRead()).first}' != expected) return false;
    return await androidInstall(apk.path);
  } on Exception {
    return false;
  } finally {
    web.close(force: true);
  }
}

/// Riapre SuperExp nella versione appena installata.
Future<void> restart() async {
  await Process.start(_executable, const [], mode: ProcessStartMode.detached);
  exit(0);
}
