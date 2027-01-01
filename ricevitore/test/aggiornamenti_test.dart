import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/aggiornamenti.dart';

const _package = 'superexp-ricevitore-linux-x64.tar.gz';
Map<String, dynamic> _release(String tag, [String file = _package]) => {
      'tag_name': tag,
      'assets': [{'name': file}],
    };

void main() {
  String? from(List<String> tags, String current) => updateFrom([for (final t in tags) _release(t)], current, _package);

  test('riconosce una versione più nuova', () {
    expect(from(['v0.2.0'], '0.1.9'), '0.2.0');
    expect(from(['v0.10.0'], '0.9.0'), '0.10.0');
    expect(from(['v1.0.0'], '1.0.0'), isNull);
    expect(from(['v0.9.0'], '1.0.0'), isNull);
  });

  test('chi usa una prova riceve anche le prove successive', () {
    expect(from(['v0.1.0-prova.5'], '0.1.0-prova.4'), '0.1.0-prova.5');
    expect(from(['v0.1.0-prova.10'], '0.1.0-prova.9'), '0.1.0-prova.10');
    expect(from(['v0.1.0-prova.3.1'], '0.1.0-prova.3'), '0.1.0-prova.3.1');
    expect(from(['v0.1.0'], '0.1.0-prova.4'), '0.1.0');
    expect(from(['v0.1.0-prova.4', 'v0.1.0-prova.3'], '0.1.0-prova.4'), isNull);
  });

  test('chi usa una versione definitiva non riceve le prove', () {
    expect(from(['v0.2.0-prova.1'], '0.1.0'), isNull);
    expect(from(['v0.3.0-prova.1', 'v0.2.0'], '0.1.0'), '0.2.0');
  });

  test('trova nel SHA256SUMS l’impronta del suo file', () {
    final sums = '${'a' * 64}  superexp-ricevitore-linux-x64.tar.gz\n${'B' * 64} *superexp-ricevitore-android.apk\n';
    expect(sumFor('superexp-ricevitore-android.apk', sums), 'b' * 64);
    expect(sumFor('superexp-ricevitore.apk', sums), isNull);
    expect(sumFor('superexp-ricevitore-android.apk', 'pagina di errore'), isNull);
  });

  test('sceglie la più nuova in qualunque ordine', () => expect(from(['v0.1.0-prova.5', 'v0.1.0-prova.7', 'v0.1.0-prova.6'], '0.1.0-prova.4'), '0.1.0-prova.7'));

  test('una versione senza il pacchetto per questo sistema non si propone', () {
    expect(updateFrom([_release('v0.2.0', 'altro.apk'), {'tag_name': 'v0.3.0'}], '0.1.0', _package), isNull);
  });

  test('una risposta diversa dal solito non dà avvisi', () {
    expect(from(['altro'], '0.1.0'), isNull);
    expect(updateFrom({'message': 'Not Found'}, '0.1.0', _package), isNull);
  });

  test('chi compila da sé non riceve avvisi', () => expect(from(['v9.0.0'], ''), isNull));
}
