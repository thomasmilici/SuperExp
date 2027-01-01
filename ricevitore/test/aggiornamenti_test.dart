import 'package:flutter_test/flutter_test.dart';
import 'package:superexp/src/aggiornamenti.dart';

void main() {
  test('riconosce una versione più nuova', () {
    expect(isNewer('0.2.0', '0.1.9'), isTrue);
    expect(isNewer('0.10.0', '0.9.0'), isTrue);
    expect(isNewer('1.0.0', '1.0.0'), isFalse);
    expect(isNewer('0.9.0', '1.0.0'), isFalse);
  });

  test('dalla prova si passa alla versione definitiva, mai il contrario', () {
    expect(isNewer('0.1.0', '0.1.0-prova.1'), isTrue);
    expect(isNewer('0.1.0-prova.2', '0.1.0'), isFalse);
  });

  test('legge la versione pubblicata su GitHub', () {
    expect(updateFrom({'tag_name': 'v0.2.0'}, '0.1.0'), '0.2.0');
    expect(updateFrom({'tag_name': 'v0.1.0'}, '0.1.0'), isNull);
    expect(updateFrom({'tag_name': 'altro'}, '0.1.0'), isNull);
    expect(updateFrom({'message': 'Not Found'}, '0.1.0'), isNull);
  });

  test('trova nel SHA256SUMS l’impronta del suo file', () {
    final sums = '${'a' * 64}  superexp-ricevitore-linux-x64.tar.gz\n${'B' * 64} *superexp-ricevitore-android.apk\n';
    expect(sumFor('superexp-ricevitore-android.apk', sums), 'b' * 64);
    expect(sumFor('superexp-ricevitore.apk', sums), isNull);
    expect(sumFor('superexp-ricevitore-android.apk', 'pagina di errore'), isNull);
  });

  test('chi compila da sé non riceve avvisi', () => expect(updateFrom({'tag_name': 'v9.0.0'}, ''), isNull));
}
