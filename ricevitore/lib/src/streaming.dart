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

enum VideoCodec {
  auto('Automatico', 'auto'),
  hevc('HEVC', 'HEVC'),
  av1('AV1', 'AV1'),
  h264('H.264', 'H.264');

  const VideoCodec(this.label, this.argument);
  final String label, argument;
}

enum AudioLayout {
  stereo('Stereo', 'stereo'),
  surround51('5.1', '5.1-surround'),
  surround71('7.1', '7.1-surround');

  const AudioLayout(this.label, this.argument);
  final String label, argument;
}

/// Il profilo scelto e le modifiche fatte a mano. Zero vuol dire "come dice il profilo".
class StreamSettings {
  const StreamSettings({
    this.quality = Quality.auto, this.height = 0, this.fps = 0, this.mbps = 0,
    this.codec = VideoCodec.auto, this.audio = AudioLayout.stereo, this.hdr = false, this.stats = false,
  });

  static const heights = [0, 720, 1080, 1440, 2160];
  static const rates = [0, 30, 60, 90, 120];
  static const bands = [0, 10, 20, 30, 40, 60, 80, 100, 150];

  final Quality quality;
  final int height, fps, mbps;
  final VideoCodec codec;
  final AudioLayout audio;
  final bool hdr, stats;

  /// Risoluzione, fotogrammi o banda non sono più quelli del profilo.
  bool get changed => height != 0 || fps != 0 || mbps != 0;

  StreamSettings copyWith({Quality? quality, int? height, int? fps, int? mbps, VideoCodec? codec, AudioLayout? audio, bool? hdr, bool? stats}) => StreamSettings(
        quality: quality ?? this.quality, height: height ?? this.height, fps: fps ?? this.fps, mbps: mbps ?? this.mbps,
        codec: codec ?? this.codec, audio: audio ?? this.audio, hdr: hdr ?? this.hdr, stats: stats ?? this.stats,
      );

  /// Un file vecchio o rovinato vale quanto le scelte predefinite.
  factory StreamSettings.fromJson(Map<String, dynamic> j) {
    int among(List<int> values, Object? value) => values.contains(value) ? value! as int : 0;
    return StreamSettings(
      quality: Quality.values.asNameMap()[j['quality']] ?? Quality.auto,
      height: among(heights, j['height']), fps: among(rates, j['fps']), mbps: among(bands, j['mbps']),
      codec: VideoCodec.values.asNameMap()[j['codec']] ?? VideoCodec.auto,
      audio: AudioLayout.values.asNameMap()[j['audio']] ?? AudioLayout.stereo,
      hdr: j['hdr'] == true, stats: j['stats'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'quality': quality.name, 'height': height, 'fps': fps, 'mbps': mbps,
        'codec': codec.name, 'audio': audio.name, 'hdr': hdr, 'stats': stats,
      };

  /// Che cosa si chiede davvero su questo schermo: mai più di quanto può mostrare.
  StreamPlan on(Screen screen) {
    final hertz = screen.hertz < 24 ? 60 : min(120, (screen.hertz + .5).floor());
    final (profileHeight, profileFps) = switch (quality) {
      Quality.auto => (2160, 120),
      Quality.fast => (1080, 120),
      Quality.balanced => (1440, 60),
      Quality.best => (2160, 60),
    };
    final tall = height == 0 ? profileHeight : height;
    final w = min(tall * 16 ~/ 9, screen.width), h = min(tall, screen.height), f = min(fps == 0 ? profileFps : fps, hertz);
    return StreamPlan(w, h, f, mbps == 0 ? _kbps(w, h, f) : mbps * 1000);
  }
}

/// Risoluzione, fotogrammi e banda di una sessione.
class StreamPlan {
  const StreamPlan(this.width, this.height, this.fps, this.kbps);
  final int width, height, fps, kbps;

  /// Per esempio "1440p a 120".
  String get label => '${heightLabel(height)} a $fps';
  int get mbps => (kbps / 1000).round();
}

String heightLabel(int height) => height == 2160 ? '4K' : '${height}p';

/// Comando per Moonlight. Il gioco lo sceglie il PC: qui si apre sempre la stessa voce.
/// Ogni scelta è scritta per intero: quello che mostra SuperExp vale più delle impostazioni salvate in Moonlight.
List<String> moonlightArguments(String host, StreamSettings settings, Screen screen) {
  final plan = settings.on(screen);
  return [
    'stream', host, 'SuperExp',
    '--resolution', '${plan.width}x${plan.height}',
    '--fps', '${plan.fps}',
    '--bitrate', '${plan.kbps}',
    '--video-codec', settings.codec.argument,
    '--audio-config', settings.audio.argument,
    settings.hdr ? '--hdr' : '--no-hdr',
    settings.stats ? '--performance-overlay' : '--no-performance-overlay',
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
  Future<void> watch(PairedPc pc, StreamSettings settings, Screen screen);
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
  Future<void> watch(PairedPc pc, StreamSettings settings, Screen screen) async {
    final (program, prefix) = _found!;
    final startedAt = DateTime.now();
    final process = await Process.start(program, [...prefix, ...moonlightArguments(pc.address, settings, screen)]);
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
