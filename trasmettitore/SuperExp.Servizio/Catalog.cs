using System.Collections.Frozen;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using SuperExp.Core.Steam;
using SuperExp.Core.Stores;

namespace SuperExp.Servizio;

/// <summary>Gioco così come lo conosce il PC, con i percorsi delle immagini.</summary>
/// <param name="Launcher">Il launcher da cui viene, se si può aprire sulla TV.</param>
/// <param name="Removable">SuperExp lo sa disinstallare da solo, senza passare dal launcher.</param>
public sealed record CatalogEntry(string Id, string Title, DateTimeOffset? LastPlayedAt, GameArtwork Artwork, GameInfo? Info, string? Launcher = null, bool Removable = false);

/// <summary>Gioco così come lo vede il ricevitore: le immagini sono impronte, i percorsi non ci sono.</summary>
public sealed record GameCard(string Id, string Title, DateTimeOffset? LastPlayedAt, string? Cover, string? Hero, string? Logo, GameInfo? Info, string? Launcher, bool Removable);

/// <summary>Launcher che si può aprire sulla TV.</summary>
/// <param name="UsesPad">Si usa già con il controller, senza puntatore.</param>
public sealed record LauncherCard(string Id, string Name, bool UsesPad);

public sealed record Library(string Revision, IReadOnlyList<GameCard> Games);

/// <summary>Gioco da installare così come lo vede il ricevitore.</summary>
/// <param name="Game">Identificativo che avrà nella libreria una volta installato, se si conosce.</param>
/// <param name="Cover">Nome della locandina, da chiedere quando serve. Può anche non esserci.</param>
public sealed record StoreCard(string Id, string Title, string Launcher, string? Game, string Cover, long? Size, string? Description);

public sealed record Store(string Revision, IReadOnlyList<StoreCard> Games);

public sealed class Catalog
{
    private sealed record State(Library Library, FrozenDictionary<string, string> Files);

    private volatile State _state = new(new Library(Revision<GameCard>([]), []), FrozenDictionary<string, string>.Empty);

    public Library Library => _state.Library;

    private volatile IReadOnlyList<LauncherCard> _launchers = [];
    public IReadOnlyList<LauncherCard> Launchers { get => _launchers; set => _launchers = value; }

    private sealed record StoreState(Store Store, FrozenDictionary<string, StoreGame> ByCover);

    private volatile StoreState _store = new(new Store(Revision<StoreCard>([]), []), FrozenDictionary<string, StoreGame>.Empty);

    /// <summary>I giochi che si possono installare.</summary>
    public Store Store => _store.Store;

    public void ReplaceStore(IEnumerable<StoreGame> games)
    {
        var all = games.DistinctBy(g => g.Id).ToList();
        var cards = all.Select(g => new StoreCard(g.Id, g.Title, g.Launcher, g.Game, Cover(g), g.Size, g.Description)).ToList();
        _store = new StoreState(new Store(Revision(cards), cards), all.ToFrozenDictionary(Cover));

        // Cambia quando il negozio cambia immagine, così il ricevitore la chiede di nuovo.
        static string Cover(StoreGame g) => Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes($"{g.Id} {g.CoverUrl}")))[..32];
    }

    /// <summary>Il gioco a cui appartiene una locandina del catalogo. Ogni altro nome non esiste.</summary>
    public StoreGame? StoreGameOf(string cover) => _store.ByCover.GetValueOrDefault(cover);

    public void Replace(IEnumerable<CatalogEntry> entries)
    {
        var files = new Dictionary<string, string>();
        var games = entries.Select(e => new GameCard(
            e.Id, e.Title, e.LastPlayedAt, Add(e.Artwork.Cover), Add(e.Artwork.Hero), Add(e.Artwork.Logo), e.Info, e.Launcher, e.Removable)).ToList();
        _state = new State(new Library(Revision(games), games), files.ToFrozenDictionary());

        string? Add(string? path)
        {
            if (path is null) return null;
            try
            {
                using var stream = File.OpenRead(path);
                var hash = Convert.ToHexStringLower(SHA256.HashData(stream));
                files.TryAdd(hash, path);
                return hash;
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return null; }
        }
    }

    /// <summary>Percorso di un'immagine del catalogo. Ogni altro nome non esiste.</summary>
    public string? FileOf(string hash) => _state.Files.GetValueOrDefault(hash);

    // La revisione è l'impronta del contenuto: resta uguale tra un riavvio e l'altro se nulla cambia.
    private static string Revision<T>(IReadOnlyList<T> games) =>
        Convert.ToHexStringLower(SHA256.HashData(JsonSerializer.SerializeToUtf8Bytes(games)))[..16];
}
