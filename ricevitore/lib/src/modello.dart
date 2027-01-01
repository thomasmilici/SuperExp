/// Informazioni pubbliche su un gioco. Quello che manca resta vuoto e non si mostra.
class GameInfo {
  const GameInfo({this.description, this.developers = const [], this.publishers = const [], this.genres = const [], this.releaseDate, this.metacritic});

  final String? description;
  final List<String> developers, publishers, genres;
  final String? releaseDate;
  final int? metacritic;

  factory GameInfo.fromJson(Map<String, dynamic> j) => GameInfo(
        description: j['description'] as String?,
        developers: _texts(j['developers']),
        publishers: _texts(j['publishers']),
        genres: _texts(j['genres']),
        releaseDate: j['releaseDate'] as String?,
        metacritic: j['metacritic'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'description': description, 'developers': developers, 'publishers': publishers,
        'genres': genres, 'releaseDate': releaseDate, 'metacritic': metacritic,
      };

  static List<String> _texts(Object? list) => [for (final t in list as List? ?? const []) t as String];
}

class Game {
  const Game({required this.id, required this.title, this.lastPlayed, this.cover, this.hero, this.logo, this.info, this.launcher, this.removable = false});

  final String id, title;
  final DateTime? lastPlayed;

  /// Impronte delle immagini, da chiedere al PC una volta sola.
  final String? cover, hero, logo;
  final GameInfo? info;

  /// Il launcher da cui viene, se il PC lo sa aprire sulla TV.
  final String? launcher;

  /// Il PC lo sa disinstallare da solo, senza passare dal launcher.
  final bool removable;

  Iterable<String> get images => [cover, hero, logo].nonNulls;

  factory Game.fromJson(Map<String, dynamic> j) => Game(
        id: j['id'] as String,
        title: j['title'] as String,
        lastPlayed: DateTime.tryParse(j['lastPlayedAt'] as String? ?? '')?.toLocal(),
        cover: j['cover'] as String?,
        hero: j['hero'] as String?,
        logo: j['logo'] as String?,
        info: j['info'] == null ? null : GameInfo.fromJson(j['info'] as Map<String, dynamic>),
        launcher: j['launcher'] as String?,
        removable: j['removable'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'title': title, 'lastPlayedAt': lastPlayed?.toUtc().toIso8601String(),
        'cover': cover, 'hero': hero, 'logo': logo, 'info': info?.toJson(),
        'launcher': launcher, 'removable': removable,
      };
}

/// Un negozio installato sul PC, da aprire sulla TV per sfogliare, installare e disinstallare.
class Launcher {
  const Launcher(this.id, this.name, {this.usesPad = false});
  final String id, name;

  /// È già fatto per il controller. Negli altri il controller muove il puntatore.
  final bool usesPad;

  factory Launcher.fromJson(Map<String, dynamic> j) => Launcher(j['id'] as String, j['name'] as String, usesPad: j['usesPad'] == true);

  /// Mentre si apre, la schermata di attesa lo mostra come un gioco.
  Game get game => Game(id: id, title: name);
}

/// Un gioco che si può installare, come lo descrive il suo negozio.
class StoreGame {
  const StoreGame({required this.id, required this.title, required this.launcher, required this.cover, this.game, this.size, this.description});

  final String id, title, launcher;

  /// Nome della locandina, da chiedere al PC quando serve. Può anche non esserci.
  final String cover;

  /// Identificativo che avrà nella libreria una volta installato, se si conosce.
  final String? game;

  /// Byte da scaricare.
  final int? size;
  final String? description;

  factory StoreGame.fromJson(Map<String, dynamic> j) => StoreGame(
        id: j['id'] as String,
        title: j['title'] as String,
        launcher: j['launcher'] as String,
        cover: j['cover'] as String,
        game: j['game'] as String?,
        size: j['size'] as int?,
        description: j['description'] as String?,
      );

  /// Lo stesso gioco, se è già sul PC. Con il titolo si trova anche quello installato da un altro negozio.
  Game? on(List<Game> games) {
    final title = _letters(this.title);
    return games.where((g) => g.id == game).firstOrNull ?? (title.isEmpty ? null : games.where((g) => _letters(g.title) == title).firstOrNull);
  }

  String? get sizeLabel {
    final size = this.size;
    if (size == null) return null;
    final gb = size / 1e9;
    return gb < 1 ? '${(size / 1e6).round()} MB' : '${gb < 10 ? gb.toStringAsFixed(1).replaceAll('.', ',') : gb.round()} GB';
  }

  static String _letters(String title) => _plain(title).replaceAll(RegExp('[^a-z0-9]'), '');
}

bool isLauncher(String? id) => id?.startsWith('launcher:') ?? false;

/// Il gioco da mettere in primo piano.
Game? lastPlayed(List<Game> games) {
  Game? best = games.firstOrNull;
  for (final g in games) {
    if (g.lastPlayed != null && (best!.lastPlayed == null || g.lastPlayed!.isAfter(best.lastPlayed!))) best = g;
  }
  return best;
}

/// Scelte di chi usa questo ricevitore: restano qui e non vanno sul PC.
class Shelf {
  const Shelf({this.later = const [], this.favorites = const {}});

  final List<String> later;
  final Set<String> favorites;

  Shelf toggleLater(String id) =>
      Shelf(later: later.contains(id) ? [...later.where((x) => x != id)] : [...later, id], favorites: favorites);

  Shelf toggleFavorite(String id) =>
      Shelf(later: later, favorites: favorites.contains(id) ? favorites.difference({id}) : {...favorites, id});

  List<Game> laterFrom(List<Game> games) => [for (final id in later) ...games.where((g) => g.id == id)];
  List<Game> favoritesFrom(List<Game> games) => [...games.where((g) => favorites.contains(g.id))];

  factory Shelf.fromJson(Map<String, dynamic> j) =>
      Shelf(later: [...(j['later'] as List).cast<String>()], favorites: {...(j['favorites'] as List).cast<String>()});

  Map<String, dynamic> toJson() => {'later': later, 'favorites': [...favorites]};
}

/// Giochi il cui titolo contiene [text], senza badare a maiuscole e accenti. Prima quelli che cominciano così, poi quelli con una parola che comincia così.
List<Game> searchGames(List<Game> games, String text) {
  final wanted = _plain(text).trim();
  if (wanted.isEmpty) return const [];
  int? place(Game g) {
    final title = _plain(g.title);
    return title.startsWith(wanted) ? 0 : title.contains(RegExp('[^a-z0-9]${RegExp.escape(wanted)}')) ? 1 : title.contains(wanted) ? 2 : null;
  }

  return [for (var i = 0; i < 3; i++) ...games.where((g) => place(g) == i)];
}

const _accents = {'àáâãäå': 'a', 'èéêë': 'e', 'ìíîï': 'i', 'òóôõöø': 'o', 'ùúûü': 'u', 'ç': 'c', 'ñ': 'n', '’‘`': "'", '–—': '-', '™®©': ''};

String _plain(String text) {
  final out = StringBuffer();
  for (final c in text.toLowerCase().split('')) {
    out.write(_accents.entries.where((e) => e.key.contains(c)).firstOrNull?.value ?? c);
  }
  return out.toString();
}

/// Minuti giocati da questo dispositivo, giorno per giorno. Serve solo la settimana in corso.
class PlayTime {
  const PlayTime([this.days = const {}]);
  final Map<String, int> days;

  static String _key(DateTime day) => '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}';
  static List<String> _week(DateTime now) => [for (var i = 1; i <= 7; i++) _key(DateTime(now.year, now.month, now.day - now.weekday + i))];

  /// Una partita conta nel giorno in cui è cominciata.
  PlayTime add(DateTime start, Duration length) {
    final key = _key(start), week = _week(start);
    return PlayTime({for (final d in days.entries) if (week.contains(d.key)) d.key: d.value, key: (days[key] ?? 0) + length.inMinutes});
  }

  /// Da lunedì a domenica.
  List<int> week(DateTime now) => [for (final day in _week(now)) days[day] ?? 0];

  factory PlayTime.fromJson(Map<String, dynamic> j) => PlayTime({for (final e in j.entries) if (e.value is int) e.key: e.value as int});
  Map<String, dynamic> toJson() => days;
}

String playedFor(int minutes) => minutes < 60 ? '$minutes min' : '${minutes ~/ 60} h${minutes % 60 == 0 ? '' : ' ${minutes % 60}'}';

const _months = ['gen', 'feb', 'mar', 'apr', 'mag', 'giu', 'lug', 'ago', 'set', 'ott', 'nov', 'dic'];

String whenPlayed(DateTime? at, DateTime now) {
  if (at == null) return 'Mai giocato';
  final days = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
  if (days <= 0) return 'Oggi';
  if (days == 1) return 'Ieri';
  if (days < 7) return '$days giorni fa';
  final day = '${at.day} ${_months[at.month - 1]}';
  return at.year == now.year ? day : '$day ${at.year}';
}
