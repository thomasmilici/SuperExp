import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'android.dart';
import 'pc.dart';

class Screen {
  const Screen(this.width, this.height, this.hertz);
  final int width, height;
  final double hertz;
}

enum Quality {
  auto('Automatica', 'Segue lo schermo collegato'),
  fast('Reattiva', 'Full HD, fino a 120 immagini al secondo'),
  balanced('Bilanciata', '1440p, 60 immagini al secondo'),
  best('Massima', '4K, 60 immagini al secondo');

  const Quality(this.label, this.description);
  final String label, description;
}

/// Comando per Moonlight. Il gioco lo sceglie il PC: qui si apre sempre la stessa voce.
List<String> moonlightArguments(String host, Quality quality, Screen screen) {
  final hertz = screen.hertz < 24 ? 60 : min(120, (screen.hertz + .5).floor());
  final (maxWidth, maxHeight, maxFps) = switch (quality) {
    Quality.auto => (3840, 2160, 120),
    Quality.fast => (1920, 1080, 120),
    Quality.balanced => (2560, 1440, 60),
    Quality.best => (3840, 2160, 60),
  };
  final width = min(maxWidth, screen.width), height = min(maxHeight, screen.height), fps = min(maxFps, hertz);
  return [
    'stream', host, 'SuperExp',
    '--resolution', '${width}x$height',
    '--fps', '$fps',
    '--bitrate', '${_kbps(width, height, fps)}',
    '--display-mode', 'fullscreen',
    '--keep-awake', '--game-optimization',
    // Uscire dallo streaming non deve chiudere il gioco.
    '--no-quit-after',
  ];
}

/// La stessa regola con cui Moonlight propone la banda.
int _kbps(int width, int height, int fps) {
  const table = [(230400, 1.0), (409920, 2.0), (921600, 5.0), (2073600, 10.0), (3686400, 20.0), (8294400, 40.0)];
  final pixels = width * height;
  var factor = pixels >= table.last.$1 ? table.last.$2 : table.first.$2;
  for (var i = 0; i < table.length - 1; i++) {
    final (p0, f0) = table[i];
    final (p1, f1) = table[i + 1];
    if (pixels >= p0 && pixels < p1) factor = f0 + (f1 - f0) * (pixels - p0) / (p1 - p0);
  }
  final frames = (fps <= 60 ? fps : sqrt(fps / 60) * 60) / 30;
  return (factor * frames * 1000).round();
}

/// Perché lo streaming non parte, con le parole da mostrare a chi gioca.
class StreamProblem implements Exception {
  const StreamProblem(this.message, {this.setup = false});
  final String message;

  /// Manca qualcosa che si sistema da questo dispositivo, nella schermata di preparazione.
  final bool setup;
  @override
  String toString() => message;
}

/// Moonlight, che si apre in modo diverso a seconda del sistema.
abstract class Moonlight {
  Moonlight();
  factory Moonlight.here() => Platform.isAndroid ? MoonlightAndroid() : MoonlightDesktop();

  /// Controlla che si possa giocare, prima di prenotare il gioco sul PC.
  Future<void> check(PairedPc pc);

  /// Apre lo streaming e torna quando finisce.
  Future<void> watch(PairedPc pc, Quality quality, Screen screen);
}

/// Linux e Windows: Moonlight è un programma avviato da SuperExp.
class MoonlightDesktop extends Moonlight {
  (String, List<String>)? _found;

  @override
  Future<void> check(PairedPc pc) async {
    _found = await findMoonlight();
    if (_found == null) throw const StreamProblem('Moonlight non è installato su questo dispositivo.');
  }

  @override
  Future<void> watch(PairedPc pc, Quality quality, Screen screen) async {
    final (program, prefix) = _found!;
    final startedAt = DateTime.now();
    final process = await Process.start(program, [...prefix, ...moonlightArguments(pc.address, quality, screen)]);
    // Se nessuno legge l'uscita, dopo un po' Moonlight si bloccherebbe.
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    final code = await process.exitCode;
    if (code != 0 || DateTime.now().difference(startedAt) < const Duration(seconds: 5)) {
      throw const StreamProblem('Lo streaming si è chiuso subito. Controlla che Apollo sia attivo sul PC e che Moonlight sia abbinato.');
    }
  }
}

/// Moonlight installato sul dispositivo, oppure null.
Future<(String, List<String>)?> findMoonlight() async {
  if (Platform.isWindows) {
    for (final root in ['ProgramFiles', 'ProgramFiles(x86)']) {
      final exe = '${Platform.environment[root]}\\Moonlight Game Streaming\\Moonlight.exe';
      if (File(exe).existsSync()) return (exe, const <String>[]);
    }
    return null;
  }
  const flatpak = 'com.moonlight_stream.Moonlight';
  if (await _works('flatpak', ['info', flatpak])) return ('flatpak', const ['run', flatpak]);
  if (await _works('which', ['moonlight'])) return ('moonlight', const <String>[]);
  return null;
}

Future<bool> _works(String program, List<String> arguments) async {
  try {
    return (await Process.run(program, arguments)).exitCode == 0;
  } on ProcessException {
    return false;
  }
}
