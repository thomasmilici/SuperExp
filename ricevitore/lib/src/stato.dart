import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import 'aggiornamenti.dart';
import 'android.dart';
import 'archivio.dart';
import 'modello.dart';
import 'moonlight.dart';
import 'pc.dart';
import 'rete.dart';
import 'streaming.dart';

enum Link { searching, notFound, confirming, connected, offline }

/// Stato unico dell'app: le schermate lo leggono e chiamano i suoi comandi.
class AppState extends ChangeNotifier {
  AppState(this.archive, {Moonlight? moonlight}) : moonlight = moonlight ?? Moonlight.here() {
    final pc = archive.read('pc'), library = archive.read('libreria'), shelf = archive.read('scelte'), settings = archive.read('impostazioni');
    if (pc != null) _pc = PairedPc.fromJson(pc);
    if (library != null) {
      _revision = library['revision'] as String?;
      games = [for (final g in library['games'] as List) Game.fromJson(g as Map<String, dynamic>)];
    }
    if (shelf != null) this.shelf = Shelf.fromJson(shelf);
    if (settings != null) streaming = StreamSettings.fromJson(settings);
    network = Network.fromJson(archive.read('rete') ?? const {});
    playTime = PlayTime.fromJson(archive.read('tempo') ?? const {});
    link = paired ? Link.offline : Link.searching;
  }

  final Archive archive;
  final Moonlight moonlight;
  PairedPc? _pc;
  String? _revision;
  Timer? _timer, _hourly;
  AppLifecycleListener? _lifecycle;
  bool _busy = false;

  Link link = Link.searching;
  List<Game> games = const [];
  Shelf shelf = const Shelf();
  StreamSettings streaming = const StreamSettings();
  PlayTime playTime = const PlayTime();
  Network network = const Network();

  /// A che punto è la prova della rete, da 0 a 1, e a quale velocità. Null se non è in corso.
  (double, int)? measuring;

  /// Perché l'ultima prova non è riuscita.
  String? measureProblem;
  bool _stopMeasuring = false, _measuredAlone = false;

  /// Perché il PC non applica le regolazioni di Apollo. Null se le applica, o se non si sa ancora.
  String? tuningProblem;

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

  /// Il problema si risolve da qui: si propone di installare Moonlight.
  bool setup = false;

  /// SuperExp sta installando Moonlight.
  bool installing = false;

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
    // Su un telefono l'app resta aperta anche quando se ne usa un'altra: lì non deve consumare batteria.
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _hidden ? null : refresh());
    _lifecycle = AppLifecycleListener(onShow: refresh);
    paired ? refresh() : search();
    _hourly = Timer.periodic(const Duration(hours: 1), (_) => _checkUpdate());
    _checkUpdate();
  }

  static bool get _hidden => switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached => true,
        _ => false,
      };

  Future<void> _checkUpdate() async {
    update = await checkUpdate() ?? update;
    if (update != null) notifyListeners();
  }

  /// Installa la versione nuova e riapre SuperExp. Mai durante una partita.
  Future<void> installNow() async {
    final version = update;
    if (updating || launching != null || version == null) return;
    updating = true;
    notifyListeners();
    final done = await installUpdate(version);
    if (done && !Platform.isAndroid) return restart();
    updating = false;
    if (!done) problem = 'Aggiornamento non riuscito. La versione che stai usando resta al suo posto.';
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _hourly?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  /// Com'è andata l'ultima ricerca, finché non si trova un PC.
  SearchReport? report;

  /// Il PC ha risposto, ma l'abbinamento non è partito o si è interrotto.
  bool answered = false;

  /// Cerca un PC e avvia l'abbinamento. Con [at] va dritto a quell'indirizzo.
  Future<void> search({String? at}) => _exclusive(() async {
        link = Link.searching;
        code = problem = null;
        answered = false;
        report = null;
        notifyListeners();
        final log = SearchReport(), pcs = <FoundPc>[];
        if (at == null) {
          pcs.addAll(await findPcs(report: log));
          problem = pcs.isEmpty ? log.advice : null;
        } else {
          log.asked = 1;
          try {
            final pc = await greet(at);
            if (pc != null) pcs.add(pc);
          } on Exception catch (e) {
            log.failed(at, e);
          }
          if (pcs.isEmpty) problem = 'All’indirizzo $at non risponde SuperExp. Controlla che sia quello scritto sul PC in "Aggiungi un dispositivo".';
        }
        if (pcs.isEmpty) {
          report = log;
          link = Link.notFound;
          return;
        }
        answered = true;
        final client = PcClient(pcs.first.address, pcs.first.port);
        try {
          final pc = await client.pair(Platform.isAndroid ? await androidDeviceName() : Platform.localHostname, pcs.first.name, (c) {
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
      }).then((_) async {
        if (!paired) return;
        unawaited(prepareStreaming());
        await refresh();
      });

  /// Subito dopo l'abbinamento sistema anche lo streaming, così il primo gioco parte senza sorprese.
  Future<void> prepareStreaming() async {
    final pc = _pc;
    if (pc == null || launching != null) return;
    try {
      await moonlight.check(pc);
    } on StreamProblem catch (e) {
      problem = e.message;
      setup = e.setup;
    } on PcProblem catch (e) {
      problem = e.message;
    } on Exception {
      return; // il PC si è appena spento: se ne riparla al primo gioco
    }
    notifyListeners();
  }

  /// Installa Moonlight, poi lo abbina.
  Future<void> installStreaming() async {
    final moonlight = this.moonlight;
    if (installing || moonlight is! MoonlightDesktop) return;
    installing = true;
    notifyListeners();
    final result = await moonlight.install();
    installing = false;
    switch (result) {
      case MoonlightInstall.done:
        clearProblem();
        await prepareStreaming();
      case MoonlightInstall.denied:
        problem = 'Windows non ha avuto il permesso, quindi Moonlight non c’è ancora. Riprova e scegli Sì con il mouse o la tastiera.';
      case MoonlightInstall.failed:
        problem = 'Moonlight non si è installato. Controlla la connessione a Internet e riprova.';
    }
    notifyListeners();
  }

  /// Quante volte di fila il PC non ha risposto.
  int _lost = 0;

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
          // Con il PC spento la ricerca un indirizzo alla volta si fa solo ogni tanto, circa ogni cinque minuti.
          final others = (await findPcs(everywhere: _lost++ % 20 == 0, common: false)).where((f) => f.address != _pc!.address);
          // Il nome può mancare, quindi non si guarda: decide il certificato.
          final moved = [for (final f in others) _pc!.at(f.address, f.port)];
          if (moved.isEmpty) rethrow;
          for (final (i, pc) in moved.indexed) {
            client.close();
            client = PcClient.of(pc);
            try {
              await _sync(client);
            } on HandshakeException {
              if (i == moved.length - 1) rethrow;
              continue; // un altro PC con SuperExp
            }
            _pc = pc;
            archive.write('pc', pc.toJson());
            break;
          }
        }
        _lost = 0;
        await _loadImages(client);
        // La prima volta la rete si prova da sola: così l'adattamento funziona anche se nessuno apre le impostazioni.
        if (!_measuredAlone && !network.measured && streaming.adapt && running == null) {
          _measuredAlone = true;
          unawaited(measure());
        }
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

  /// Prova la rete tra il PC e questo dispositivo. Dura circa dieci secondi.
  Future<void> measure() async {
    if (measuring != null || !paired) return;
    measuring = (0, 0);
    measureProblem = null;
    _stopMeasuring = false;
    notifyListeners();
    final client = PcClient.of(_pc!);
    try {
      final result = await measureNetwork(
        client, network,
        onStep: (done, mbps) {
          measuring = (done, mbps);
          notifyListeners();
        },
        stop: () => _stopMeasuring || launching != null,
      );
      if (result != null) _learn(result);
    } on PcProblem catch (e) {
      measureProblem = e.message;
    } on Exception {
      measureProblem = 'La prova si è interrotta. Controlla che il PC sia acceso.';
    } finally {
      client.close();
      measuring = null;
      notifyListeners();
    }
  }

  void stopMeasuring() => _stopMeasuring = true;

  void _learn(Network value) {
    network = value;
    archive.write('rete', value.toJson());
  }

  /// Chiede al PC se può cambiare le impostazioni di Apollo.
  Future<void> askTuning() async {
    if (!paired) return;
    final client = PcClient.of(_pc!);
    try {
      tuningProblem = await client.canTune() ? null : 'Apri SuperExp sul PC e scegli "Attiva le regolazioni".';
    } on PcProblem catch (e) {
      tuningProblem = e.message;
    } on Exception {
      // Il PC è spento: si saprà al prossimo gioco.
    } finally {
      client.close();
      notifyListeners();
    }
  }

  // Un PC non ancora preparato non impedisce di giocare: il motivo si legge nella qualità avanzata.
  Future<void> _tune(PcClient client) async {
    try {
      await client.tune(streaming.onPc(network));
      tuningProblem = null;
    } on PcProblem catch (e) {
      tuningProblem = e.message;
    } on TimeoutException {
      tuningProblem = 'L’ultima volta il PC non ha finito in tempo.';
    }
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
    setup = false;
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
    setup = false;
    notifyListeners();
    final client = PcClient.of(_pc!);
    var left = false;
    try {
      await moonlight.check(_pc!);
      // Cambiare Apollo lo fa ripartire: con il gioco già aperto lo streaming da riprendere andrebbe perso.
      if (running != game.id) await _tune(client);
      await client.launch(game.id, page: page);
      final startedAt = DateTime.now();
      try {
        final stats = await moonlight.watch(_pc!, streaming, screen, network);
        // Con la banda scelta a mano una perdita dice poco della rete.
        if (stats != null) _learn(network.after(stats, DateTime.now().difference(startedAt), learn: streaming.adapt && streaming.mbps == 0));
      } finally {
        if (!isLauncher(game.id)) _played(startedAt, DateTime.now().difference(startedAt));
      }
      left = await _stillOpen(client, game);
    } on StreamProblem catch (e) {
      problem = e.message;
      setup = e.setup;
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

  void _played(DateTime from, Duration lasted) {
    if (lasted.inMinutes == 0) return;
    playTime = playTime.add(from, lasted);
    archive.write('tempo', playTime.toJson());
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
