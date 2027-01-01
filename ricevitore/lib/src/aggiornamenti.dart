import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Versione di questa copia, scritta quando si crea il pacchetto. Vuota per chi compila da sé.
const appVersion = String.fromEnvironment('VERSIONE');

const _releases = 'https://api.github.com/repos/thomasmilici/SuperExp/releases?per_page=30';
const _downloads = 'https://github.com/thomasmilici/SuperExp/releases/download';

String get _package => switch (Platform.operatingSystem) {
      'android' => 'superexp-ricevitore-android.apk',
      'windows' => 'superexp-ricevitore-windows-x64.exe',
      _ => 'superexp-ricevitore-linux-x64.tar.gz',
    };

// Letto prima di sostituire i file: dopo, il sistema direbbe dov'è finita la copia vecchia.
final _executable = Platform.resolvedExecutable;

final _version = RegExp(r'^(\d{1,6})\.(\d{1,6})\.(\d{1,6})(?:-([0-9A-Za-z.]{1,40}))?$');

/// Confronta due numeri di versione. La definitiva viene dopo tutte le sue prove, e prova.10 dopo prova.9.
int _compare(RegExpMatch a, RegExpMatch b) {
  for (var i = 1; i <= 3; i++) {
    final difference = int.parse(a[i]!) - int.parse(b[i]!);
    if (difference != 0) return difference;
  }
  final x = a[4]?.split('.'), y = b[4]?.split('.');
  if (x == null || y == null) return (x == null ? 1 : 0) - (y == null ? 1 : 0);
  for (var i = 0; i < x.length && i < y.length; i++) {
    final m = int.tryParse(x[i]), n = int.tryParse(y[i]);
    final difference = m != null && n != null ? m - n : x[i].compareTo(y[i]);
    if (difference != 0) return difference;
  }
  return x.length - y.length;
}

/// La versione più nuova di [current] che contiene [package]. Le prove si propongono solo a chi ne usa già una.
String? updateFrom(Object? releases, String current, String package) {
  final mine = _version.firstMatch(current);
  if (mine == null || releases is! List) return null;
  var best = mine;
  for (final release in releases) {
    if (release case {'tag_name': final String tag, 'assets': final List<dynamic> assets} when tag.startsWith('v')) {
      final found = _version.firstMatch(tag.substring(1));
      if (found == null || found[4] != null && mine[4] == null) continue;
      if (_compare(found, best) > 0 && assets.any((a) => a is Map && a['name'] == package)) best = found;
    }
  }
  return best == mine ? null : best[0];
}

/// Chiede a GitHub le versioni pubblicate. Senza rete non succede nulla: si riprova più tardi.
Future<String?> checkUpdate() async {
  if (appVersion.isEmpty) return null;
  final web = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await web.getUrl(Uri.parse(_releases));
    request.headers.set('Accept', 'application/vnd.github+json');
    final reply = await request.close().timeout(const Duration(seconds: 15));
    return updateFrom(jsonDecode(await utf8.decodeStream(reply)), appVersion, _package);
  } on Exception {
    return null;
  } finally {
    web.close(force: true);
  }
}

/// Lo stesso script dell'installazione, contenuto nel pacchetto: scarica, controlla l'impronta e sostituisce.
Future<bool> installUpdate(String version) async {
  final folder = p.dirname(_executable);
  // Lo script da solo prende l'ultima definitiva: qui serve proprio la versione proposta.
  final environment = {'SUPEREXP_BASE': '$_downloads/v$version'};
  try {
    final result = Platform.isWindows
        ? await Process.run('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', p.join(folder, 'installa.ps1')], environment: environment)
        : await Process.run('bash', [p.join(folder, 'installa.sh')], environment: environment);
    return result.exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// Riapre SuperExp nella versione appena installata.
Future<void> restart() async {
  await Process.start(_executable, const [], mode: ProcessStartMode.detached);
  exit(0);
}
