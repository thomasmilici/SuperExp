import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'pc.dart';

/// Che cosa ha detto Moonlight alla fine di una partita.
class SessionStats {
  const SessionStats({required this.loss, this.latency, this.decode});

  /// Immagini perse per strada, in percentuale.
  final double loss;

  /// Millisecondi di andata e ritorno, e per aprire ogni immagine.
  final double? latency, decode;
}

/// Legge le statistiche finali dall'uscita di Moonlight, una riga per volta. Vale l'ultimo riepilogo.
class StatsReader {
  bool _final = false;
  double? _loss, _latency, _decode;

  void add(String line) {
    if (line.contains('Global video stats')) _final = true;
    if (!_final) return;
    double? after(String label) {
      final at = line.indexOf(label);
      return at < 0 ? null : double.tryParse(RegExp(r'^\s*([\d.]+)').firstMatch(line.substring(at + label.length))?.group(1) ?? '');
    }

    _loss = after('Frames dropped by your network connection:') ?? _loss;
    _latency = after('Average network latency:') ?? _latency;
    _decode = after('Average decoding time:') ?? _decode;
  }

  SessionStats? get result => _loss == null ? null : SessionStats(loss: _loss!, latency: _latency, decode: _decode);
}

/// Quello che si sa della rete tra il PC e questo dispositivo: l'ultima prova e come sono andate le partite.
class Network {
  const Network({this.mbps = 0, this.loss = 0, this.delay = 0, this.jitter = 0, this.measuredAt, this.ease = 1, this.guard = 0, this.last});

  /// Velocità più alta a cui i pacchetti sono arrivati, in Mbps. Zero se la prova non è mai stata fatta.
  final int mbps;

  /// Percentuale persa a quella velocità; millisecondi di ritardo e di quanto oscilla.
  final double loss, delay, jitter;
  final DateTime? measuredAt;

  /// Parte della banda da usare davvero: scende dopo una partita disturbata e risale piano dopo quelle pulite.
  final double ease;

  /// Quanto proteggere i pacchetti: 0 come di solito, 1 di più, 2 al massimo.
  final int guard;
  final SessionStats? last;

  bool get measured => measuredAt != null;

  Verdict get verdict => loss >= 1 || mbps < 30 || delay > 40
      ? Verdict.weak
      : loss >= .1 || mbps < 80 || delay > 15 || jitter > 15 ? Verdict.good : Verdict.great;

  /// Banda da non superare, in kbps. Il resto della rete serve agli altri dispositivi e agli imprevisti.
  int? get limit => measured ? max(5000, (mbps * 700 * ease).round()) : null;

  /// Pacchetti in più ogni cento, oppure null per lasciare la scelta di Apollo.
  int? get protection => const [null, 30, 45][guard];

  /// Una prova nuova cancella le prudenze di prima: la rete può essere cambiata.
  Network measuredAs({required int mbps, required double loss, required double delay, required double jitter, required DateTime at}) =>
      Network(mbps: mbps, loss: loss, delay: delay, jitter: jitter, measuredAt: at, guard: loss < .1 ? 0 : loss < 1 ? 1 : 2, last: last);

  /// Impara da una partita finita. Una breve e pulita non prova nulla, e se [learn] è falso si ricorda solo com'è andata.
  Network after(SessionStats stats, Duration played, {bool learn = true}) {
    final (newEase, newGuard) = !learn
        ? (ease, guard)
        : stats.loss >= 1
        ? (max(.4, ease * .8), min(2, guard + 1))
        : stats.loss < .1 && played >= const Duration(minutes: 10) ? (min(1.0, ease * 1.1), guard) : (ease, guard);
    return Network(mbps: mbps, loss: loss, delay: delay, jitter: jitter, measuredAt: measuredAt, ease: newEase, guard: newGuard, last: stats);
  }

  factory Network.fromJson(Map<String, dynamic> j) {
    double number(Object? v, [double otherwise = 0]) => v is num ? v.toDouble() : otherwise;
    final at = j['measuredAt'], last = j['last'];
    return Network(
      mbps: number(j['mbps']).round(), loss: number(j['loss']), delay: number(j['delay']), jitter: number(j['jitter']),
      measuredAt: at is String ? DateTime.tryParse(at) : null,
      ease: number(j['ease'], 1).clamp(.4, 1), guard: number(j['guard']).round().clamp(0, 2),
      last: last is Map && last['loss'] is num
          ? SessionStats(loss: number(last['loss']), latency: (last['latency'] as num?)?.toDouble(), decode: (last['decode'] as num?)?.toDouble())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'mbps': mbps, 'loss': loss, 'delay': delay, 'jitter': jitter, 'measuredAt': measuredAt?.toIso8601String(), 'ease': ease, 'guard': guard,
        if (last case final l?) 'last': {'loss': l.loss, 'latency': l.latency, 'decode': l.decode},
      };
}

/// Com'è la rete, detto a chi gioca.
enum Verdict {
  great('Rete ottima', 'Regge anche la qualità più alta.'),
  good('Rete buona', 'Si gioca bene, purché la banda resti sotto il limite misurato.'),
  weak('Rete debole', 'Un cavo di rete è la cura migliore. Senza cavo aiuta il Wi-Fi a 5 GHz, vicino al router.');

  const Verdict(this.title, this.advice);
  final String title, advice;
}

/// Una velocità provata.
class ProbeStep {
  const ProbeStep(this.mbps, this.loss, this.jitter);
  final int mbps;
  final double loss, jitter;
}

const _ladder = [15, 30, 60, 100, 150, 200];

/// Sale di velocità finché i pacchetti arrivano, poi cerca meglio il limite. [probe] prova una velocità, [onStep] dice a che punto si è.
/// Torna null se [stop] dice di smettere.
Future<ProbeStep?> climb(Future<ProbeStep> Function(int mbps) probe, {void Function(double done, int mbps)? onStep, bool Function()? stop}) async {
  ProbeStep? best;
  // Una rete senza fili può perdere qualcosa a ogni velocità: conta quando comincia a perdere di più.
  double usual = 0;
  bool clean(ProbeStep s) => s.loss <= usual + .5;
  for (final (i, mbps) in _ladder.indexed) {
    if (stop?.call() ?? false) return null;
    onStep?.call(i / (_ladder.length + 1), mbps);
    final step = await probe(mbps);
    if (best == null) usual = min(step.loss, 5);
    if (best == null || clean(step)) {
      best = step;
      continue;
    }
    final middle = (best.mbps + mbps) ~/ 2;
    if (stop?.call() ?? false) return null;
    onStep?.call(_ladder.length / (_ladder.length + 1), middle);
    final between = await probe(middle);
    return clean(between) ? between : best;
  }
  return best;
}

/// Misura la rete con pacchetti come quelli dello streaming. Dura circa dieci secondi.
Future<Network?> measureNetwork(PcClient client, Network before, {void Function(double done, int mbps)? onStep, bool Function()? stop}) async {
  final delays = <double>[];
  for (var i = 0; i < 12; i++) {
    final watch = Stopwatch()..start();
    await client.health();
    delays.add(watch.elapsedMicroseconds / 1000);
  }
  delays.sort();
  final address = client.address;
  final best = await climb((mbps) async {
    final ticket = await client.probeTicket(mbps);
    final step = await _receiveAside(address, ticket, mbps);
    if (step == null) throw const PcProblem('probe_lost', 'I pacchetti di prova non arrivano. Controlla che PC e dispositivo siano sulla stessa rete.');
    return step;
  }, onStep: onStep, stop: stop);
  return best == null
      ? null
      : before.measuredAs(mbps: best.mbps, loss: best.loss, jitter: best.jitter, delay: delays[delays.length ~/ 2], at: DateTime.now());
}

// In un isolato a parte: mentre si disegna una schermata i pacchetti si accumulerebbero e sembrerebbero persi.
// Sta in una funzione sua perché l'isolato riceve solo questi tre valori, e non il collegamento con il PC.
Future<ProbeStep?> _receiveAside(String address, List<int> ticket, int mbps) => Isolate.run(() => receiveProbe(address, ticket, mbps));

/// Chiede i pacchetti di prova con il permesso [ticket] e conta quelli arrivati. Null se non ne arriva nessuno.
Future<ProbeStep?> receiveProbe(String address, List<int> ticket, int mbps, {int port = 47810}) async {
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  try {
    try {
      final unix = Platform.isLinux || Platform.isAndroid;
      socket.setRawOption(RawSocketOption.fromInt(unix ? 1 : 0xffff, unix ? 8 : 0x1002, 4 << 20)); // spazio per i pacchetti in arrivo
    } on SocketException {
      // Resta lo spazio deciso dal sistema.
    }
    final host = InternetAddress(address), hello = [...'superexp?p'.codeUnits, ...ticket];
    final watch = Stopwatch()..start(), travel = <int>[];
    final seen = <int>{};
    var total = 0, last = 0, done = false;
    socket.listen((event) {
      if (event != RawSocketEvent.read) return;
      for (Datagram? packet; (packet = socket.receive()) != null;) {
        final data = packet!.data;
        if (packet.address != host || data.length < 12) continue;
        final head = ByteData.sublistView(data);
        total = head.getInt32(4);
        last = watch.elapsedMilliseconds;
        if (!seen.add(head.getInt32(0))) continue;
        travel.add(watch.elapsedMicroseconds - head.getUint32(8));
        done = head.getInt32(0) == total - 1;
      }
    });
    // Il saluto può perdersi: si ripete finché non arriva qualcosa.
    while (seen.isEmpty && watch.elapsedMilliseconds < 2000) {
      socket.send(hello, host, port);
      for (var i = 0; i < 10 && seen.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }
    if (seen.isEmpty) return null;
    while (!done && watch.elapsedMilliseconds - last < 400) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    travel.sort();
    return ProbeStep(mbps, 100 * (1 - seen.length / total), (travel[travel.length * 95 ~/ 100] - travel.first) / 1000);
  } finally {
    socket.close();
  }
}
