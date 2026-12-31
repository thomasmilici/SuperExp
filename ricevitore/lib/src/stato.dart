import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'aggiornamenti.dart';
import 'archivio.dart';
import 'modello.dart';
import 'pc.dart';
import 'streaming.dart';

enum Link { searching, notFound, confirming, connected, offline }

/// Stato unico dell'app: le schermate lo leggono e chiamano i suoi comandi.
class AppState extends ChangeNotifier {
  AppState(this.archive) {
    final pc = archive.read('pc'), library = archive.read('libreria'), shelf = archive.read('scelte'), settings = archive.read('impostazioni');
    if (pc != null) _pc = PairedPc.fromJson(pc);
    if (library != null) {
      _revision = library['revision'] as String?;
      games = [for (final g in library['games'] as List) Game.fromJson(g as Map<String, dynamic>)];
    }
    if (shelf != null) this.shelf = Shelf.fromJson(shelf);
    quality = Quality.values.asNameMap()[settings?['quality']] ?? Quality.auto;
    link = paired ? Link.offline : Link.searching;
  }

  final Archive archive;
  PairedPc? _pc;
  String? _revision;
  Timer? _timer, _daily;
  bool _busy = false;

  Link link = Link.searching;
  List<Game> games = const [];
  Shelf shelf = const Shelf();
  Quality quality = Quality.auto;

  /// Codice da confrontare con quello sul PC.
  String? code;

  /// Gioco aperto adesso sul PC.
  String? running;

  /// Gioco che si sta avviando o trasmettendo.
  Game? launching;

  /// Ultimo problema da spiegare a chi gioca.
  String? problem;

  /// Versione più nuova da installare.
  String? update;
  bool updating = false;

  bool get paired => _pc != null;
  String get pcName => _pc?.name ?? 'PC';
  List<Game> get later => shelf.laterFrom(games);
  List<Game> get favorites => shelf.favoritesFrom(games);
  Game? get featured => games.where((g) => g.id == running).firstOrNull ?? lastPlayed(games);
  int get imagesTotal => {for (final g in games) ...g.images}.length;
  int get imagesReady => {for (final g in games) ...g.images}.where((h) => archive.image(h).existsSync()).length;

  File? image(String? hash) {
    if (hash == null) return null;
    final file = archive.image(hash);
    return file.existsSync() ? file : null;
  }

  void start() {
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => refresh());
    paired ? refresh() : search();
    _daily = Timer.periodic(const Duration(days: 1), (_) => _checkUpdate());
    _checkUpdate();
  }

  Future<void> _checkUpdate() async {
    update = await checkUpdate() ?? update;
    if (update != null) notifyListeners();
  }

  /// Installa la versione nuova e riapre SuperExp. Mai durante una partita.
  Future<void> installNow() async {
    if (updating || launching != null) return;
    updating = true;
    notifyListeners();
    if (await installUpdate()) return restart();
    updating = false;
    problem = 'Aggiornamento non riuscito. La versione che stai usando resta al suo posto.';
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _daily?.cancel();
    super.dispose();
  }

  /// Cerca un PC e avvia l'abbinamento.
  Future<void> search() => _exclusive(() async {
        link = Link.searching;
        code = problem = null;
        notifyListeners();
        final pcs = await findPcs();
        if (pcs.isEmpty) {
          link = Link.notFound;
          return;
        }
        final client = PcClient(pcs.first.address, pcs.first.port);
        try {
          final pc = await client.pair(Platform.localHostname, pcs.first.name, (c) {
            code = c;
            link = Link.confirming;
            notifyListeners();
          });
          archive.write('pc', pc.toJson());
          _pc = pc;
          link = Link.offline;
        } on PcProblem catch (e) {
          problem = e.message;
          link = Link.notFound;
        } on Exception {
          problem = 'Il collegamento con il PC si è interrotto.';
          link = Link.notFound;
        } finally {
          code = null;
          client.close();
        }
      }).then((_) => paired ? refresh() : null);

  /// Aggiorna libreria e stato del PC. A PC spento resta quello che c'è.
  Future<void> refresh() async {
    if (!paired || launching != null) return;
    await _exclusive(() async {
      var client = PcClient.of(_pc!);
      try {
        try {
          await _sync(client);
        } on PcProblem {
          rethrow;
        } on Exception {
          // Il PC può aver cambiato indirizzo. Il certificato fissato garantisce che sia ancora lui.
          final again = (await findPcs()).where((f) => f.name == _pc!.name).firstOrNull;
          if (again == null || again.address == _pc!.address) rethrow;
          client.close();
          final moved = _pc!.at(again.address, again.port);
          client = PcClient.of(moved);
          await _sync(client);
          _pc = moved;
          archive.write('pc', moved.toJson());
        }
        await _loadImages(client);
      } on PcProblem catch (e) {
        if (e.notPaired) return forget();
        link = Link.offline;
      } on Exception {
        link = Link.offline;
        running = null;
      } finally {
        client.close();
      }
    });
  }

  Future<void> _sync(PcClient client) async {
    final library = await client.sync(_revision);
    running = await client.runningGame();
    link = Link.connected;
    if (library != null) {
      _revision = library.$1;
      games = library.$2;
      archive.write('libreria', {'revision': _revision, 'games': [for (final g in games) g.toJson()]});
    }
    notifyListeners();
  }

  // Prima le locandine, che si vedono tutte insieme; poi sfondi e loghi.
  Future<void> _loadImages(PcClient client) async {
    final wanted = {...games.map((g) => g.cover).nonNulls, ...games.expand((g) => g.images)};
    var complete = true;
    for (final hash in wanted.where((h) => !archive.image(h).existsSync())) {
      final bytes = await client.image(hash);
      if (bytes == null) {
        complete = false;
        continue;
      }
      archive.saveImage(hash, bytes);
      notifyListeners();
    }
    if (complete && wanted.isNotEmpty) archive.keepImages(wanted);
  }

  void toggleLater(Game game) => _shelf(shelf.toggleLater(game.id));
  void toggleFavorite(Game game) => _shelf(shelf.toggleFavorite(game.id));

  void _shelf(Shelf value) {
    shelf = value;
    archive.write('scelte', value.toJson());
    notifyListeners();
  }

  void chooseQuality(Quality value) {
    quality = value;
    archive.write('impostazioni', {'quality': value.name});
    notifyListeners();
  }

  /// Dimentica il PC. Libreria e scelte restano.
  void forget() {
    _pc = null;
    archive.delete('pc');
    link = Link.notFound;
    problem = 'Questo dispositivo va abbinato di nuovo.';
    notifyListeners();
  }

  void clearProblem() {
    problem = null;
    notifyListeners();
  }

  /// Prenota il gioco sul PC, apre Moonlight e torna quando lo streaming finisce.
  Future<void> play(Game game, Screen screen) async {
    if (launching != null || !paired) return;
    launching = game;
    problem = null;
    notifyListeners();
    final client = PcClient.of(_pc!);
    try {
      final moonlight = await findMoonlight();
      if (moonlight == null) {
        problem = 'Moonlight non è installato su questo dispositivo.';
        return;
      }
      await client.launch(game.id);
      final (program, prefix) = moonlight;
      final startedAt = DateTime.now();
      final process = await Process.start(program, [...prefix, ...moonlightArguments(_pc!.address, quality, screen)]);
      // Se nessuno legge l'uscita, dopo un po' Moonlight si bloccherebbe.
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      final code = await process.exitCode;
      if (code != 0 || DateTime.now().difference(startedAt) < const Duration(seconds: 5)) {
        problem = 'Lo streaming si è chiuso subito. Controlla che Apollo sia attivo sul PC e che Moonlight sia abbinato.';
      }
    } on PcProblem catch (e) {
      problem = e.message;
    } on Exception {
      problem = 'Il PC non risponde. Controlla che sia acceso.';
      link = Link.offline;
    } finally {
      client.close();
      launching = null;
      notifyListeners();
    }
    unawaited(refresh());
  }

  Future<void> _exclusive(Future<void> Function() work) async {
    if (_busy) return;
    _busy = true;
    try {
      await work();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
