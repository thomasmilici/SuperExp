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
  const Game({required this.id, required this.title, this.lastPlayed, this.cover, this.hero, this.logo, this.info});

  final String id, title;
  final DateTime? lastPlayed;

  /// Impronte delle immagini, da chiedere al PC una volta sola.
  final String? cover, hero, logo;
  final GameInfo? info;

  Iterable<String> get images => [cover, hero, logo].nonNulls;

  factory Game.fromJson(Map<String, dynamic> j) => Game(
        id: j['id'] as String,
        title: j['title'] as String,
        lastPlayed: DateTime.tryParse(j['lastPlayedAt'] as String? ?? '')?.toLocal(),
        cover: j['cover'] as String?,
        hero: j['hero'] as String?,
        logo: j['logo'] as String?,
        info: j['info'] == null ? null : GameInfo.fromJson(j['info'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'title': title, 'lastPlayedAt': lastPlayed?.toUtc().toIso8601String(),
        'cover': cover, 'hero': hero, 'logo': logo, 'info': info?.toJson(),
      };
}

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
