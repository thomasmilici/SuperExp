import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// File del ricevitore: collegamento al PC, libreria, scelte e immagini. Si leggono anche a PC spento.
class Archive {
  Archive(this.folder) {
    Directory(p.join(folder, 'immagini')).createSync(recursive: true);
  }

  final String folder;

  Map<String, dynamic>? read(String name) {
    try {
      return jsonDecode(File(p.join(folder, '$name.json')).readAsStringSync()) as Map<String, dynamic>;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null; // file rovinato: si riparte senza
    }
  }

  void write(String name, Map<String, dynamic> value) {
    final file = p.join(folder, '$name.json');
    final temporary = File('$file.nuovo')..writeAsStringSync('');
    // Il collegamento contiene il token: solo questo utente deve poterlo leggere.
    // Su Android la cartella dell'app è già chiusa alle altre.
    if (!Platform.isWindows && !Platform.isAndroid) Process.runSync('chmod', ['600', temporary.path]);
    temporary
      ..writeAsStringSync(jsonEncode(value), flush: true)
      ..renameSync(file);
  }

  void delete(String name) {
    final file = File(p.join(folder, '$name.json'));
    if (file.existsSync()) file.deleteSync();
  }

  File image(String hash) => File(p.join(folder, 'immagini', p.basename(hash)));

  void saveImage(String hash, List<int> bytes) {
    final file = image(hash);
    File('${file.path}.nuovo')
      ..writeAsBytesSync(bytes, flush: true)
      ..renameSync(file.path);
  }

  /// Toglie le immagini di giochi disinstallati o sostituite da altre più grandi.
  void keepImages(Set<String> hashes) {
    for (final file in Directory(p.join(folder, 'immagini')).listSync().whereType<File>()) {
      if (!hashes.contains(p.basename(file.path))) file.deleteSync();
    }
  }
}
