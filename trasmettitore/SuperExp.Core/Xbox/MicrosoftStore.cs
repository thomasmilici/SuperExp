using System.Text.Json;
using SuperExp.Core.Steam;

namespace SuperExp.Core.Xbox;

/// <summary>
/// Schede e immagini dei giochi dell'app Xbox, cercate con la famiglia del pacchetto: nessun abbinamento per titolo.
/// Nessuna chiave, ma l'indirizzo non è documentato e può cambiare: ogni problema vale "nessuna scheda".
/// </summary>
public sealed class MicrosoftStore(HttpClient web)
{
    // Il negozio dà le categorie solo in inglese. Quelle sconosciute restano come sono.
    private static readonly Dictionary<string, string> Genres = new(StringComparer.OrdinalIgnoreCase)
    {
        ["Action & adventure"] = "Azione e avventura", ["Card & board"] = "Carte e tavolo", ["Classics"] = "Classici", ["Educational"] = "Educativo",
        ["Family & kids"] = "Famiglia", ["Fighting"] = "Combattimento", ["Multi-Player Online Battle Arena"] = "MOBA", ["Music"] = "Musica",
        ["Platformer"] = "Piattaforme", ["Puzzle & trivia"] = "Rompicapo e quiz", ["Racing & flying"] = "Corse e volo", ["Role playing"] = "Gioco di ruolo",
        ["Shooter"] = "Sparatutto", ["Simulation"] = "Simulazione", ["Sports"] = "Sport", ["Strategy"] = "Strategia", ["Other"] = "Altro",
    };

    public async Task<GameData?> GetAsync(string packageFamily, CancellationToken cancel = default)
    {
        try
        {
            return Parse(await web.GetStringAsync("https://displaycatalog.mp.microsoft.com/v7.0/products/lookup?alternateId=PackageFamilyName"
                + $"&value={Uri.EscapeDataString(packageFamily)}&market=IT&languages=it-IT&fieldsTemplate=Details", cancel));
        }
        catch (HttpRequestException) { return null; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return null; }
    }

    /// <summary>Un gioco con lo stesso titolo, per i launcher che non hanno un catalogo proprio.</summary>
    public async Task<GameData?> FindAsync(string title, CancellationToken cancel = default)
    {
        try
        {
            var found = ParseSearch(await web.GetStringAsync("https://displaycatalog.mp.microsoft.com/v7.0/productFamilies/autosuggest?market=IT&languages=it-IT&productFamilyNames=Games"
                + $"&query={Uri.EscapeDataString(title)}", cancel), title);
            return found is null ? null : Parse(await web.GetStringAsync("https://displaycatalog.mp.microsoft.com/v7.0/products?market=IT&languages=it-IT&fieldsTemplate=Details"
                + $"&bigIds={Uri.EscapeDataString(found)}", cancel));
        }
        catch (HttpRequestException) { return null; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return null; }
    }

    public static string? ParseSearch(string json, string title)
    {
        var wanted = GameTitle.Letters(title);
        if (wanted.Length == 0) return null;
        try
        {
            using var document = JsonDocument.Parse(json);
            // Lo stesso gioco a volte ha una scheda a parte per il PC: "VALORANT per PC".
            return ((JsonElement?)document.RootElement).Get("Results").Items().SelectMany(r => r.Get("Products").Items())
                .FirstOrDefault(p => p.Get("Title").Text() is { } name && GameTitle.Letters(name) is var letters && (letters == wanted || letters == wanted + "PERPC"))
                .Get("ProductId").Text();
        }
        catch (JsonException) { return null; }
    }

    public static GameData? Parse(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            if (((JsonElement?)document.RootElement).Get("Products").Items().FirstOrDefault() is not { } first) return null;
            JsonElement? product = first;
            var texts = product.Get("LocalizedProperties").Items().FirstOrDefault();
            var images = texts.Get("Images").Items().ToList();
            var info = new GameInfo(
                Description(texts),
                One(texts.Get("DeveloperName").Text()),
                One(texts.Get("PublisherName").Text()),
                [.. product.Get("Properties").Get("Categories").Items().Select(c => c.Text()).OfType<string>().Select(c => Genres.GetValueOrDefault(c, c))],
                StoreDate.Write(product.Get("MarketProperties").Items().FirstOrDefault().Get("OriginalReleaseDate").Text()),
                null);
            return new GameData(info, Pick(images, 1200, "Poster", "BrandedKeyArt", "BoxArt"), Pick(images, 2560, "SuperHeroArt", "TitledHeroArt", "Screenshot"),
                StoreTitle: texts.Get("ProductTitle").Text());
        }
        catch (JsonException) { return null; }
    }

    internal static string? Description(JsonElement? texts) => texts.Get("ShortDescription").Text() ?? texts.Get("ProductDescription").Text()?.Split('\n')[0].Trim();

    internal static string? Pick(List<JsonElement?> images, int widest, params string[] purposes)
    {
        var best = purposes.Select(p => images.Where(i => i.Get("ImagePurpose").Text() == p).MaxBy(i => i.Get("Width").Number() ?? 0)).FirstOrDefault(i => i is not null);
        if (best.Get("Uri").Text() is not { } uri || best.Get("Width").Number() is not { } width || width <= 0) return null;
        return $"{(uri.StartsWith("//", StringComparison.Ordinal) ? "https:" : "")}{uri}?w={Math.Min(widest, width)}&q=90&format=jpg";
    }

    private static IReadOnlyList<string> One(string? value) => value is null ? [] : [value];
}
