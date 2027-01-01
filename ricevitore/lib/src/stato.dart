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
    if (settings != null) streaming = StreamSettings.fromJson(settings);
    playTime = PlayTime.fromJson(archive.read('tempo') ?? const {});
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
  StreamSettings streaming = const StreamSettings();
  PlayTime playTime = const PlayTime();

  /// Codice da confrontare con quello sul PC.
  String? code;

  /// Gioco aperto adesso sul PC.
  String? running;

  /// Gioco che si sta avviando o trasmettendo.
  Game? launching;

  /// Il PC sta chiudendo il gioco, su richiesta fatta da qui.
  bool closing = false;

  /// Launcher che il PC sa aprire sulla TV.
  List<Launcher> launchers = const [];

  /// Giochi che si possono installare dai launcher.
  List<StoreGame> store = const [];
  String? _storeRevision;
  final _covers = <String>{}, _noCover = <String>{};
  bool _loadingCovers = false;

  /// Gioco che il PC sta disinstallando, su richiesta fatta da qui.
  Game? removing;

  /// Ultimo problema da spiegare a chi gioca.
  String? problem;

  /// Versione più nuova da installare.
  String? update;
  bool updating = false;

  bool get paired => _pc != null;
  Quality get quality => streaming.quality;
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
    launchers = await client.launchers();
    final offered = await client.store(_storeRevision);
    if (offered != null) {
      _storeRevision = offered.$1;
      store = offered.$2;
      if (store.isNotEmpty) archive.keepCovers({for (final g in store) g.cover});
    }
    _noCover.clear();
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

  List<StoreGame> storeOf(String launcher) => [...store.where((g) => g.launcher == launcher)];

  /// La locandina di un gioco da installare. Se manca la chiede al PC, e quando arriva le schermate si aggiornano.
  File? storeCover(StoreGame game) {
    final file = archive.cover(game.cover);
    if (file.existsSync()) return file;
    if (paired && link == Link.connected && !_noCover.contains(game.cover)) {
      _covers
        ..remove(game.cover)
        ..add(game.cover);
      unawaited(_loadCovers());
    }
    return null;
  }

  Future<void> _loadCovers() async {
    if (_loadingCovers) return;
    _loadingCovers = true;
    final client = PcClient.of(_pc!);
    // Prima le ultime chieste: chi scorre in fretta ha già superato le altre.
    Future<void> work() async {
      while (_covers.isNotEmpty) {
        final name = _covers.last;
        _covers.remove(name);
        List<int>? bytes;
        try {
          bytes = await client.storeCover(name);
        } on Exception {
          // Si riprova al prossimo aggiornamento, come per quelle che il negozio non ha.
        }
        bytes == null ? _noCover.add(name) : archive.saveCover(name, bytes);
        if (bytes != null) notifyListeners();
      }
    }

    await Future<void>.delayed(Duration.zero); // mentre si disegna non si può avvisare chi disegna
    await Future.wait([for (var i = 0; i < 4; i++) work()]);
    client.close();
    _loadingCovers = false;
  }

  void toggleLater(Game game) => _shelf(shelf.toggleLater(game.id));
  void toggleFavorite(Game game) => _shelf(shelf.toggleFavorite(game.id));

  void _shelf(Shelf value) {
    shelf = value;
    archive.write('scelte', value.toJson());
    notifyListeners();
  }

  /// Un profilo nuovo vale per intero: risoluzione, fotogrammi e banda scelti a mano si tolgono.
  void chooseQuality(Quality value) => setStreaming(streaming.copyWith(quality: value, height: 0, fps: 0, mbps: 0));

  void setStreaming(StreamSettings value) {
    streaming = value;
    archive.write('impostazioni', value.toJson());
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
  /// Il risultato dice se il gioco è rimasto aperto sul PC.
  Future<bool> play(Game game, Screen screen) => _stream(game, screen);

  /// Apre un launcher sulla TV e torna quando lo si lascia. Con [page] si apre sulla pagina di un gioco, se il launcher lo permette.
  Future<void> openLauncher(Launcher launcher, Screen screen, {Game? page}) => _stream(launcher.game, screen, page: page?.id);

  /// Apre il launcher sulla pagina da cui si installa un gioco del catalogo.
  Future<void> install(StoreGame game, Screen screen) async {
    final launcher = launchers.where((l) => l.id == game.launcher).firstOrNull;
    if (launcher != null) await _stream(launcher.game, screen, page: game.id);
  }

  Future<bool> _stream(Game game, Screen screen, {String? page}) async {
    if (launching != null || !paired) return false;
    launching = game;
    problem = null;
    notifyListeners();
    final client = PcClient.of(_pc!);
    var left = false;
    try {
      final moonlight = await findMoonlight();
      if (moonlight == null) {
        problem = 'Moonlight non è installato su questo dispositivo.';
        return false;
      }
      await client.launch(game.id, page: page);
      final (program, prefix) = moonlight;
      final startedAt = DateTime.now();
      final process = await Process.start(program, [...prefix, ...moonlightArguments(_pc!.address, streaming, screen)]);
      // Se nessuno legge l'uscita, dopo un po' Moonlight si bloccherebbe.
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      final code = await process.exitCode;
      final lasted = DateTime.now().difference(startedAt);
      if (code != 0 || lasted < const Duration(seconds: 5)) {
        problem = 'Lo streaming si è chiuso subito. Controlla che Apollo sia attivo sul PC e che Moonlight sia abbinato.';
      }
      if (lasted.inMinutes > 0 && !isLauncher(game.id)) {
        playTime = playTime.add(startedAt, lasted);
        archive.write('tempo', playTime.toJson());
      }
      left = await _stillOpen(client, game) && problem == null;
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
    return left;
  }

  // Si chiede prima di togliere l'attesa, così la Home non compare per un attimo.
  Future<bool> _stillOpen(PcClient client, Game game) async {
    try {
      running = await client.runningGame();
      // Un launcher non resta aperto: il PC lo lascia pochi secondi dopo lo streaming. Prima non si può avviare altro.
      for (var i = 0; i < 15 && isLauncher(game.id) && running == game.id; i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        running = await client.runningGame();
      }
      return running == game.id && !isLauncher(game.id);
    } on Exception {
      return false; // se ne accorge l'aggiornamento subito dopo
    }
  }

  /// Chiude il gioco aperto sul PC e aspetta che lo sia davvero.
  Future<void> closeGame() async {
    final id = running;
    if (id == null || closing) return;
    closing = true;
    notifyListeners();
    await _tell((client) async {
      await client.quitGame(id);
      for (var i = 0; i < 30; i++) {
        running = await client.runningGame();
        if (running != id) return;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      problem = 'Il gioco non si è chiuso. Prova a chiuderlo dal PC.';
    });
    closing = false;
    notifyListeners();
  }

  /// Disinstalla un gioco e aspetta che sparisca dalla libreria del PC.
  Future<void> uninstall(Game game) async {
    if (removing != null) return;
    removing = game;
    notifyListeners();
    await _tell((client) async {
      await client.uninstall(game.id);
      for (var i = 0; i < 60; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        await _sync(client);
        if (games.every((g) => g.id != game.id)) return;
      }
      problem = '${game.title} è ancora sul PC. Prova a disinstallarlo dal suo launcher.';
    });
    removing = null;
    notifyListeners();
  }

  /// Sospende il PC. Il gioco aperto resta in memoria.
  Future<void> sleepPc() => _tell((client) async {
        await client.sleep();
        link = Link.offline;
        running = null;
      });

  Future<void> _tell(Future<void> Function(PcClient client) command) async {
    if (!paired) return;
    final client = PcClient.of(_pc!);
    try {
      await command(client);
    } on PcProblem catch (e) {
      problem = e.message;
    } on Exception {
      problem = 'Il PC non risponde. Controlla che sia acceso.';
      link = Link.offline;
      running = null;
    } finally {
      client.close();
      notifyListeners();
    }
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
