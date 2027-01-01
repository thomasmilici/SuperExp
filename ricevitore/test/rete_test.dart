import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/rete.dart';
import 'package:superexp/src/streaming.dart';

void main() {
  const tv = Screen(2560, 1440, 120);
  final at = DateTime(2027);
  Network measured(int mbps, {double loss = 0, double delay = 3, double jitter = 1}) => const Network().measuredAs(mbps: mbps, loss: loss, delay: delay, jitter: jitter, at: at);

  group('adattamento', () {
    test('senza prova della rete non cambia nulla', () {
      expect(const StreamSettings().on(tv).kbps, const StreamSettings().on(tv, const Network()).kbps);
      expect(const StreamSettings().onPc(const Network(), moonlightTakesOptions: true).toJson(), {'lossProtection': null, 'maxMbps': null, 'encoder': null});
    });

    test('una rete veloce lascia la qualità piena, una lenta la riduce un passo alla volta', () {
      (int, int, int) plan(int mbps) {
        final p = const StreamSettings().on(tv, measured(mbps));
        return (p.height, p.fps, p.mbps);
      }

      expect(plan(200), (1440, 120, 57));
      expect(plan(60), (1440, 120, 42), reason: 'basta un po’ meno banda');
      expect(plan(40), (1080, 120, 28));
      expect(plan(15), (720, 60, 10));
    });

    test('quello che si sceglie a mano resta com’è', () {
      final slow = measured(20);
      expect(const StreamSettings(mbps: 80).on(tv, slow).kbps, 80000);
      expect(const StreamSettings(height: 1440, fps: 120).on(tv, slow), isA<StreamPlan>().having((p) => (p.height, p.fps, p.mbps), 'scelte', (1440, 120, 14)));
      expect(const StreamSettings(quality: Quality.best).on(tv, slow).height, 1440);
      expect(const StreamSettings(adapt: false).on(tv, slow).kbps, const StreamSettings().on(tv).kbps);
    });

    test('i colori pieni chiedono il doppio della banda', () {
      expect(const StreamSettings(fullColor: true, adapt: false).on(tv).kbps, const StreamSettings().on(tv).kbps * 2);
    });

    test('dopo una partita disturbata usa meno banda e protegge di più, poi risale', () {
      const hour = Duration(hours: 1);
      var network = measured(100);
      final full = network.limit!;
      network = network.after(const SessionStats(loss: 2), hour);
      expect(network.limit, closeTo(full * .8, 1));
      expect(network.protection, 30);
      for (var i = 0; i < 20; i++) {
        network = network.after(const SessionStats(loss: 5), hour);
      }
      expect(network.limit, closeTo(full * .4, 1), reason: 'non scende senza fine');
      expect(network.protection, 45);
      expect(network.after(const SessionStats(loss: 0), const Duration(minutes: 2)).ease, network.ease, reason: 'due minuti non provano nulla');
      for (var i = 0; i < 20; i++) {
        network = network.after(const SessionStats(loss: 0), hour);
      }
      expect(network.limit, full);
      expect(network.after(const SessionStats(loss: 9), hour, learn: false).limit, full);
      expect(Network.fromJson(network.toJson()).toJson(), network.toJson());
    });

    test('senza prova impara lo stesso dalle partite', () {
      final network = const Network().after(const SessionStats(loss: 3), const Duration(hours: 1));
      expect(const StreamSettings().on(tv, network).kbps, lessThan(const StreamSettings().on(tv).kbps));
    });

    test('un file rovinato vale come nessuna prova', () {
      expect(Network.fromJson({'mbps': 'x', 'measuredAt': 3, 'ease': -4, 'guard': 9, 'last': 1}).limit, isNull);
    });

    test('il PC riceve la banda solo se Moonlight non la accetta', () {
      final pc = const StreamSettings(encoder: Encoder.accurate, protection: Protection.high).onPc(measured(100, loss: 2), moonlightTakesOptions: false);
      expect(pc.toJson(), {'lossProtection': 35, 'maxMbps': 70, 'encoder': 'accurate'});
      expect(const StreamSettings(mbps: 20).onPc(measured(100, loss: 2), moonlightTakesOptions: false).toJson(), {'lossProtection': 45, 'maxMbps': 20, 'encoder': null});
    });

    test('il giudizio segue la misura', () {
      expect(measured(200).verdict, Verdict.great);
      expect(measured(60).verdict, Verdict.good);
      expect(measured(200, loss: 3).verdict, Verdict.weak);
      expect(measured(200, delay: 60).verdict, Verdict.weak);
    });
  });

  group('ricerca del limite', () {
    Future<(ProbeStep?, List<int>)> run(double Function(int mbps) loss, {bool Function()? stop}) async {
      final tried = <int>[];
      final best = await climb((mbps) async {
        tried.add(mbps);
        return ProbeStep(mbps, loss(mbps), 1);
      }, stop: stop);
      return (best, tried);
    }

    test('si ferma dove i dati cominciano a perdersi', () async {
      final (best, tried) = await run((m) => m > 85 ? 20 : 0);
      expect(best!.mbps, 80);
      expect(tried, [15, 30, 60, 100, 80]);
    });

    test('se tutto passa arriva in cima', () async => expect((await run((_) => 0)).$1!.mbps, 200));

    test('una rete che perde sempre un po’ non sembra più lenta di quella che è', () async {
      final (best, _) = await run((m) => m > 120 ? 30 : 1.2);
      expect(best!.mbps, 100);
      expect(best.loss, 1.2);
    });

    test('si può interrompere', () async => expect((await run((_) => 0, stop: () => true)).$1, isNull));
  });

  test('legge le statistiche che Moonlight scrive alla fine', () {
    final reader = StatsReader();
    for (final line in '''
00:00:03 - SDL Info (0): Frames dropped by your network connection: 77.00%
00:10:00 - SDL Info (0): Global video stats
Frames dropped by your network connection: 1.25%
Frames dropped due to network jitter: 0.10%
Average network latency: 4 ms (variance: 1 ms)
Average decoding time: 2.31 ms'''.split('\n')) {
      reader.add(line);
    }
    expect((reader.result!.loss, reader.result!.latency, reader.result!.decode), (1.25, 4, 2.31));
    expect(StatsReader().result, isNull);
  });

  group('pacchetti di prova', () {
    /// Un PC che spedisce [count] pacchetti e ne salta alcuni. Il primo saluto si perde.
    Future<RawDatagramSocket> pc(int count, bool Function(int i) lost) async {
      final socket = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
      var hellos = 0;
      socket.listen((e) async {
        final hello = e == RawSocketEvent.read ? socket.receive() : null;
        if (hello == null || ++hellos != 2) return;
        expect(hello.data, [...'superexp?p'.codeUnits, 1, 2, 3]);
        final watch = Stopwatch()..start();
        for (var i = 0; i < count; i++) {
          if (i % 20 == 0) await Future<void>.delayed(const Duration(milliseconds: 2));
          if (!lost(i)) socket.send((ByteData(1400)..setInt32(0, i)..setInt32(4, count)..setUint32(8, watch.elapsedMicroseconds)).buffer.asUint8List(), hello.address, hello.port);
        }
      });
      addTearDown(socket.close);
      return socket;
    }

    test('conta quelli persi', () async {
      final socket = await pc(400, (i) => i % 50 == 49);
      final step = await receiveProbe('127.0.0.1', [1, 2, 3], 60, port: socket.port);
      expect(step!.loss, closeTo(2, .01));
      expect(step.jitter, inInclusiveRange(0, 100));
    });

    test('se non arriva nulla lo dice', () async {
      final socket = await pc(10, (_) => true);
      expect(await receiveProbe('127.0.0.1', [1, 2, 3], 60, port: socket.port), isNull);
    });
  });
}
