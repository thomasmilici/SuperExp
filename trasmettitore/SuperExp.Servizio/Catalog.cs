using System.Collections.Frozen;
using System.Security.Cryptography;
using System.Text.Json;
using SuperExp.Core.Steam;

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

public sealed class Catalog
{
    private sealed record State(Library Library, FrozenDictionary<string, string> Files);

    private volatile State _state = new(new Library(Revision([]), []), FrozenDictionary<string, string>.Empty);

    public Library Library => _state.Library;

    private volatile IReadOnlyList<LauncherCard> _launchers = [];
    public IReadOnlyList<LauncherCard> Launchers { get => _launchers; set => _launchers = value; }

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
    private static string Revision(IReadOnlyList<GameCard> games) =>
        Convert.ToHexStringLower(SHA256.HashData(JsonSerializer.SerializeToUtf8Bytes(games)))[..16];
}
