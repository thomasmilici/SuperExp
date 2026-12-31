import 'dart:io';
import 'dart:math';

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
