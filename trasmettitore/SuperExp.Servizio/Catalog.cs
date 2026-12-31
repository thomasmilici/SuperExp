using System.Collections.Frozen;
using System.Security.Cryptography;
using System.Text.Json;
using SuperExp.Core.Steam;

namespace SuperExp.Servizio;

/// <summary>Gioco così come lo conosce il PC, con i percorsi delle immagini.</summary>
public sealed record CatalogEntry(string Id, string Title, DateTimeOffset? LastPlayedAt, GameArtwork Artwork, GameInfo? Info);

/// <summary>Gioco così come lo vede il ricevitore: le immagini sono impronte, i percorsi non ci sono.</summary>
public sealed record GameCard(string Id, string Title, DateTimeOffset? LastPlayedAt, string? Cover, string? Hero, string? Logo, GameInfo? Info);

public sealed record Library(string Revision, IReadOnlyList<GameCard> Games);

public sealed class Catalog
{
    private sealed record State(Library Library, FrozenDictionary<string, string> Files);

    private volatile State _state = new(new Library(Revision([]), []), FrozenDictionary<string, string>.Empty);

    public Library Library => _state.Library;

    public void Replace(IEnumerable<CatalogEntry> entries)
    {
        var files = new Dictionary<string, string>();
        var games = entries.Select(e => new GameCard(
            e.Id, e.Title, e.LastPlayedAt, Add(e.Artwork.Cover), Add(e.Artwork.Hero), Add(e.Artwork.Logo), e.Info)).ToList();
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
