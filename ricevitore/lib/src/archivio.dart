import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// File del ricevitore: collegamento al PC, libreria, scelte e immagini. Si leggono anche a PC spento.
class Archive {
  Archive(this.folder) {
    Directory(p.join(folder, 'immagini')).createSync(recursive: true);
    Directory(p.join(folder, 'catalogo')).createSync();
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

  /// Le locandine dei giochi da installare stanno a parte: sono tante e si prendono solo se qualcuno le guarda.
  File cover(String name) => File(p.join(folder, 'catalogo', p.basename(name)));

  void saveImage(String hash, List<int> bytes) => _save(image(hash), bytes);
  void saveCover(String name, List<int> bytes) => _save(cover(name), bytes);

  static void _save(File file, List<int> bytes) {
    File('${file.path}.nuovo')
      ..writeAsBytesSync(bytes, flush: true)
      ..renameSync(file.path);
  }

  /// Toglie le immagini di giochi disinstallati o sostituite da altre più grandi.
  void keepImages(Set<String> hashes) => _keep('immagini', hashes);
  void keepCovers(Set<String> names) => _keep('catalogo', names);

  void _keep(String inside, Set<String> names) {
    for (final file in Directory(p.join(folder, inside)).listSync().whereType<File>()) {
      if (!names.contains(p.basename(file.path))) file.deleteSync();
    }
  }
}
