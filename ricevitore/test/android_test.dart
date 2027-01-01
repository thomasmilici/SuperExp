import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/android.dart';
import 'package:superexp/src/pc.dart';
import 'package:superexp/src/rete.dart';
import 'package:superexp/src/streaming.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('superexp/android');
  final asked = <MethodCall>[];
  late Map<String, Future<Object?> Function(Map<Object?, Object?> a)> replies;

  const pc = PairedPc(address: '192.168.0.9', port: 1, name: 'PC', fingerprint: '', token: '');
  const screen = Screen(1920, 1080, 60);
  const unreachable = 'unreachable';
  Matcher problem(String words) => throwsA(isA<StreamProblem>().having((p) => p.message, 'messaggio', contains(words)));

  setUp(() {
    asked.clear();
    replies = {'linked': (_) async => true, 'stream': (_) async => <Object?, Object?>{}};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      asked.add(call);
      final arguments = call.arguments;
      return replies[call.method]?.call(arguments is Map ? arguments : const {});
    });
  });

  Iterable<String> names() => asked.map((c) => c.method);

  group('abbinamento con Apollo', () {
    test('se è già fatto non si ripete', () async {
      await MoonlightAndroid(deliver: (_, _) => fail('non serve')).check(pc);
      expect(names(), ['linked']);
      expect(asked.single.arguments, {'host': '192.168.0.9', 'port': 47989});
    });

    test('altrimenti lo fa da solo: lo stesso codice va ad Apollo e al PC, che si richiede finché Apollo non aspetta', () async {
      final pins = <String>[];
      replies['linked'] = (_) async => false;
      replies['link'] = (_) async {
        while (pins.length < 3) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        return true;
      };
      await MoonlightAndroid(pause: const Duration(milliseconds: 1), deliver: (_, pin) async {
        pins.add(pin);
        return pins.length == 3;
      }).check(pc);
      final sent = (asked.last.arguments as Map)['pin'];
      expect(sent, matches(r'^\d{4}$'));
      expect(pins, [sent, sent, sent]);
    });

    test('due richieste insieme, dopo il collegamento al PC e dal primo gioco, abbinano una volta sola', () async {
      replies['linked'] = (_) async => false;
      replies['link'] = (_) async => true;
      final moonlight = MoonlightAndroid(deliver: (_, _) async => true);
      await Future.wait([moonlight.check(pc), moonlight.check(pc)]);
      expect(names(), ['linked', 'link']);
    });

    test('se Apollo rifiuta lo dice', () async {
      replies['linked'] = (_) async => false;
      replies['link'] = (_) async => false;
      await expectLater(MoonlightAndroid(deliver: (_, _) async => true).check(pc), problem('abbinare'));
    });

    test('se Apollo chiude mentre il PC aspetta, non si resta appesi', () async {
      replies['linked'] = (_) async => false;
      replies['link'] = (_) => throw PlatformException(code: unreachable);
      await expectLater(MoonlightAndroid(pause: const Duration(milliseconds: 1), deliver: (_, _) async => false).check(pc), problem('Apollo non risponde'));
    });

    test('il motivo del PC arriva com’è, per esempio la password di Apollo', () async {
      replies['linked'] = (_) async => false;
      replies['link'] = (_) => Future.delayed(const Duration(milliseconds: 20), () => throw PlatformException(code: unreachable));
      await expectLater(
        MoonlightAndroid(deliver: (_, _) => throw const PcProblem('apollo_password', 'Scrivi la password sul PC.')).check(pc),
        throwsA(isA<PcProblem>().having((p) => p.code, 'codice', 'apollo_password')),
      );
      // La richiesta rimasta in sospeso fallisce dopo: non deve diventare un errore di nessuno.
      await Future<void>.delayed(const Duration(milliseconds: 40));
    });
  });

  test('se Apollo non risponde lo dice prima di prenotare il gioco', () async {
    replies['linked'] = (_) => throw PlatformException(code: unreachable);
    await expectLater(MoonlightAndroid().check(pc), problem('Apollo non risponde'));
  });

  group('streaming', () {
    Future<SessionStats?> watch(StreamSettings settings, [Network network = const Network()]) => MoonlightAndroid().watch(pc, settings, screen, network);

    test('chiede la voce SuperExp con tutte le regolazioni scelte', () async {
      await watch(const StreamSettings(
        quality: Quality.fast, mbps: 30, codec: VideoCodec.hevc, audio: AudioLayout.surround51,
        hdr: true, pacing: true, smallPackets: true, audioOnPc: true, swapButtons: true, stats: true,
      ));
      expect(asked.single.arguments, {
        'host': '192.168.0.9', 'port': 47989, 'app': 'SuperExp',
        'width': 1920, 'height': 1080, 'fps': 60, 'kbps': 30000,
        'codec': 'hevc', 'audio': 'surround51', 'hdr': true, 'pacing': true, 'smallPackets': true, 'audioOnPc': true, 'swapButtons': true, 'stats': true,
      });
    });

    test('con una rete debole chiede meno banda', () async {
      await watch(const StreamSettings(), Network(mbps: 20, measuredAt: DateTime(2027)));
      expect((asked.single.arguments as Map)['kbps'], lessThanOrEqualTo(14000));
    });

    test('a fine partita dice quante immagini si sono perse', () async {
      replies['stream'] = (_) async => {'problem': null, 'loss': 1.5, 'decode': 6.0};
      final stats = await watch(const StreamSettings());
      expect((stats!.loss, stats.decode), (1.5, 6.0));
    });

    test('se il video non è mai arrivato non inventa statistiche', () async => expect(await watch(const StreamSettings()), isNull));

    test('mostra il motivo se qualcosa va storto', () async {
      replies['stream'] = (_) async => {'problem': 'Dal PC non arriva il video.'};
      await expectLater(watch(const StreamSettings()), problem('Dal PC non arriva il video.'));
    });

    test('se ad Apollo manca la voce SuperExp, dice che cosa fare sul PC', () async {
      replies['stream'] = (_) => throw PlatformException(code: 'no_entry');
      await expectLater(watch(const StreamSettings()), problem('Prepara questo PC'));
    });
  });

  test('il PC vede il nome del telefono, non "localhost"', () async {
    replies['deviceName'] = (_) async => 'Tablet del salotto';
    expect(await androidDeviceName(), 'Tablet del salotto');
  });
}
