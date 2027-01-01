import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'android.dart';
import 'moonlight.dart';
import 'pc.dart';
import 'rete.dart';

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

/// Chi apre le immagini che arrivano.
enum VideoDecoder {
  auto('Automatica', 'auto'),
  hardware('Scheda video', 'hardware'),
  software('Processore', 'software');

  const VideoDecoder(this.label, this.argument);
  final String label, argument;
}

/// Pacchetti in più, per ricostruire quelli persi. Vale sul PC.
enum Protection {
  auto('Automatica', null),
  low('Minima', 10),
  normal('Normale', 20),
  high('Alta', 35),
  highest('Massima', 50);

  const Protection(this.label, this.percent);
  final String label;
  final int? percent;
}

/// Quanto la scheda video del PC lavora su ogni immagine. I nomi viaggiano verso il PC.
enum Encoder {
  auto('Come in Apollo'),
  fast('Veloce'),
  balanced('Equilibrata'),
  accurate('Accurata');

  const Encoder(this.label);
  final String label;
}

/// Il profilo scelto e le modifiche fatte a mano. Zero vuol dire "come dice il profilo".
class StreamSettings {
  const StreamSettings({
    this.quality = Quality.auto, this.height = 0, this.fps = 0, this.mbps = 0, this.adapt = true,
    this.codec = VideoCodec.auto, this.decoder = VideoDecoder.auto, this.audio = AudioLayout.stereo,
    this.protection = Protection.auto, this.encoder = Encoder.auto,
    this.hdr = false, this.fullColor = false, this.vsync = true, this.pacing = false, this.smallPackets = false,
    this.audioOnPc = false, this.swapButtons = false, this.stats = false,
  });

  static const heights = [0, 720, 1080, 1440, 2160];
  static const rates = [0, 30, 60, 90, 120];
  static const bands = [0, 10, 20, 30, 40, 60, 80, 100, 150];

  final Quality quality;
  final int height, fps, mbps;

  /// La banda segue quello che si sa della rete.
  final bool adapt;
  final VideoCodec codec;
  final VideoDecoder decoder;
  final AudioLayout audio;
  final Protection protection;
  final Encoder encoder;
  final bool hdr, fullColor, vsync, pacing, smallPackets, audioOnPc, swapButtons, stats;

  /// Risoluzione, fotogrammi o banda non sono più quelli del profilo.
  bool get changed => height != 0 || fps != 0 || mbps != 0;

  StreamSettings copyWith({
    Quality? quality, int? height, int? fps, int? mbps, bool? adapt, VideoCodec? codec, VideoDecoder? decoder, AudioLayout? audio,
    Protection? protection, Encoder? encoder, bool? hdr, bool? fullColor, bool? vsync, bool? pacing, bool? smallPackets, bool? audioOnPc, bool? swapButtons, bool? stats,
  }) => StreamSettings(
        quality: quality ?? this.quality, height: height ?? this.height, fps: fps ?? this.fps, mbps: mbps ?? this.mbps, adapt: adapt ?? this.adapt,
        codec: codec ?? this.codec, decoder: decoder ?? this.decoder, audio: audio ?? this.audio,
        protection: protection ?? this.protection, encoder: encoder ?? this.encoder,
        hdr: hdr ?? this.hdr, fullColor: fullColor ?? this.fullColor, vsync: vsync ?? this.vsync, pacing: pacing ?? this.pacing, smallPackets: smallPackets ?? this.smallPackets,
        audioOnPc: audioOnPc ?? this.audioOnPc, swapButtons: swapButtons ?? this.swapButtons, stats: stats ?? this.stats,
      );

  /// Un file vecchio o rovinato vale quanto le scelte predefinite.
  factory StreamSettings.fromJson(Map<String, dynamic> j) {
    int among(List<int> values, Object? value) => values.contains(value) ? value! as int : 0;
    T named<T extends Enum>(List<T> values, Object? name) => values.asNameMap()[name] ?? values.first;
    return StreamSettings(
      quality: named(Quality.values, j['quality']),
      height: among(heights, j['height']), fps: among(rates, j['fps']), mbps: among(bands, j['mbps']), adapt: j['adapt'] != false,
      codec: named(VideoCodec.values, j['codec']), decoder: named(VideoDecoder.values, j['decoder']), audio: named(AudioLayout.values, j['audio']),
      protection: named(Protection.values, j['protection']), encoder: named(Encoder.values, j['encoder']),
      hdr: j['hdr'] == true, fullColor: j['fullColor'] == true, vsync: j['vsync'] != false, pacing: j['pacing'] == true, smallPackets: j['smallPackets'] == true,
      audioOnPc: j['audioOnPc'] == true, swapButtons: j['swapButtons'] == true, stats: j['stats'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'quality': quality.name, 'height': height, 'fps': fps, 'mbps': mbps, 'adapt': adapt,
        'codec': codec.name, 'decoder': decoder.name, 'audio': audio.name, 'protection': protection.name, 'encoder': encoder.name,
        'hdr': hdr, 'fullColor': fullColor, 'vsync': vsync, 'pacing': pacing, 'smallPackets': smallPackets,
        'audioOnPc': audioOnPc, 'swapButtons': swapButtons, 'stats': stats,
      };

  /// Che cosa si chiede davvero su questo schermo: mai più di quanto può mostrare e, se si adatta, di quanto la rete porta.
  StreamPlan on(Screen screen, [Network network = const Network()]) {
    final hertz = screen.hertz < 24 ? 60 : min(120, (screen.hertz + .5).floor());
    final (profileHeight, profileFps) = switch (quality) {
      Quality.auto => (2160, 120),
      Quality.fast => (1080, 120),
      Quality.balanced => (1440, 60),
      Quality.best => (2160, 60),
    };
    var tall = height == 0 ? profileHeight : height, f = min(fps == 0 ? profileFps : fps, hertz);
    int w() => min(tall * 16 ~/ 9, screen.width);
    int h() => min(tall, screen.height);
    int ideal() => _kbps(w(), h(), f) * (fullColor ? 2 : 1);
    if (mbps != 0) return StreamPlan(w(), h(), f, mbps * 1000);

    final limit = adapt ? network.limit : null;
    if (limit != null && quality == Quality.auto) {
      // Con poca banda un'immagine più piccola è più pulita. I fotogrammi si tolgono dopo: nei giochi si sentono di più.
      bool poor() => ideal() > limit * 1.6;
      void shrink(int least) {
        for (final smaller in heights.reversed) {
          if (height == 0 && poor() && smaller >= least && smaller < h()) tall = smaller;
        }
      }

      shrink(1080);
      if (fps == 0 && f > 60 && poor()) f = 60;
      shrink(720);
    }
    final kbps = (ideal() * (adapt ? network.ease : 1)).round();
    return StreamPlan(w(), h(), f, limit == null ? kbps : min(kbps, limit));
  }

  /// Le regolazioni che applica il PC. Se Moonlight non accetta la banda da qui, la fa rispettare Apollo.
  PcTuning onPc(Network network, {required bool moonlightTakesOptions}) {
    final limit = adapt ? network.limit : null;
    return PcTuning(
      lossProtection: protection.percent ?? (adapt ? network.protection : null),
      maxMbps: moonlightTakesOptions ? null : mbps != 0 ? mbps : limit == null ? null : limit ~/ 1000,
      encoder: encoder == Encoder.auto ? null : encoder.name,
    );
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
List<String> moonlightArguments(String host, StreamSettings settings, Screen screen, [Network network = const Network()]) {
  final plan = settings.on(screen, network);
  String toggle(String name, bool on) => on ? '--$name' : '--no-$name';
  return [
    'stream', host, 'SuperExp',
    '--resolution', '${plan.width}x${plan.height}',
    '--fps', '${plan.fps}',
    '--bitrate', '${plan.kbps}',
    '--video-codec', settings.codec.argument,
    '--audio-config', settings.audio.argument,
    '--video-decoder', settings.decoder.argument,
    // Senza questa opzione la misura la sceglie Moonlight; 1024 è la più piccola che accetta.
    if (settings.smallPackets) ...['--packet-size', '1024'],
    toggle('hdr', settings.hdr),
    toggle('yuv444', settings.fullColor),
    toggle('vsync', settings.vsync),
    toggle('frame-pacing', settings.vsync && settings.pacing),
    toggle('audio-on-host', settings.audioOnPc),
    toggle('swap-gamepad-buttons', settings.swapButtons),
    toggle('performance-overlay', settings.stats),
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

  /// Apre lo streaming e torna quando finisce, con le statistiche se Moonlight le dice.
  Future<SessionStats?> watch(PairedPc pc, StreamSettings settings, Screen screen, Network network);

  /// Risoluzione, formato e le altre scelte si possono passare da qui.
  bool get takesOptions;
}

/// Linux e Windows: Moonlight è un programma avviato da SuperExp.
class MoonlightDesktop extends Moonlight {
  Command? _found;

  /// Ultimo PC a cui Moonlight risulta abbinato: si controlla una volta sola, finché tutto va bene.
  String? _linked;

  Future<MoonlightInstall> install() => installMoonlight();

  Future<void>? _checking;

  @override
  bool get takesOptions => true;

  // Dopo l'abbinamento si controlla da soli, e intanto può partire un gioco: il controllo è lo stesso per tutti e due.
  @override
  Future<void> check(PairedPc pc) => _checking ??= _check(pc).whenComplete(() => _checking = null);

  Future<void> _check(PairedPc pc) async {
    final found = _found = await findMoonlight();
    if (found == null) throw const StreamProblem('Per vedere i giochi qui serve Moonlight, un programma gratuito. Lo scarico e lo installo io.', setup: true);
    if (_linked == pc.fingerprint) return;
    if (!await isLinked(found, pc.address)) {
      final client = PcClient.of(pc);
      try {
        if (!await linkMoonlight(found, pc.address, client.deliverPin)) {
          throw const StreamProblem('Moonlight non riesce a collegarsi ad Apollo sul PC. Riprova tra poco.');
        }
      } finally {
        client.close();
      }
    }
    _linked = pc.fingerprint;
  }

  @override
  Future<SessionStats?> watch(PairedPc pc, StreamSettings settings, Screen screen, Network network) async {
    final (program, prefix) = _found!;
    final startedAt = DateTime.now();
    final process = await Process.start(program, [...prefix, ...moonlightArguments(pc.address, settings, screen, network)]);
    // L'uscita va letta tutta, altrimenti dopo un po' Moonlight si bloccherebbe. In fondo ci sono le statistiche.
    final stats = StatsReader();
    Future<void> read(Stream<List<int>> output) => output.transform(const Utf8Decoder(allowMalformed: true)).transform(const LineSplitter()).forEach(stats.add);
    final reading = Future.wait([read(process.stdout), read(process.stderr)]);
    final code = await process.exitCode;
    await reading.timeout(const Duration(seconds: 1), onTimeout: () => const []);
    if (code != 0 || DateTime.now().difference(startedAt) < const Duration(seconds: 5)) {
      _linked = null; // forse l'abbinamento è stato tolto sul PC: la prossima volta si ricontrolla
      throw const StreamProblem('Lo streaming si è chiuso subito. Controlla che Apollo sia attivo sul PC e riprova.');
    }
    return stats.result;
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
  if (await runQuietly('flatpak', ['info', flatpakMoonlight]) == 0) return ('flatpak', const ['run', flatpakMoonlight]);
  if (await runQuietly('which', ['moonlight']) == 0) return ('moonlight', const <String>[]);
  return File(ownMoonlight).existsSync() ? (ownMoonlight, const <String>[]) : null;
}
