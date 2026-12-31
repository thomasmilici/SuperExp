using System.Globalization;
using System.Text.Json;
using SuperExp.Core.Steam;

namespace SuperExp.Core.Xbox;

/// <summary>
/// Schede e immagini dei giochi dell'app Xbox, cercate con la famiglia del pacchetto: nessun abbinamento per titolo.
/// Nessuna chiave, ma l'indirizzo non è documentato e può cambiare: ogni problema vale "nessuna scheda".
/// </summary>
public sealed class MicrosoftStore(HttpClient web)
{
    private static readonly string[] Months = ["gen", "feb", "mar", "apr", "mag", "giu", "lug", "ago", "set", "ott", "nov", "dic"];

    // Il negozio dà le categorie solo in inglese. Quelle sconosciute restano come sono.
    private static readonly Dictionary<string, string> Genres = new()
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

    public static GameData? Parse(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            if (((JsonElement?)document.RootElement).Get("Products").Items().FirstOrDefault() is not { } first) return null;
            JsonElement? product = first;
            var texts = product.Get("LocalizedProperties").Items().FirstOrDefault();
            var images = texts.Get("Images").Items().ToList();
            var description = texts.Get("ShortDescription").Text() ?? texts.Get("ProductDescription").Text()?.Split('\n')[0].Trim();
            var info = new GameInfo(
                description,
                One(texts.Get("DeveloperName").Text()),
                One(texts.Get("PublisherName").Text()),
                [.. product.Get("Properties").Get("Categories").Items().Select(c => c.Text()).OfType<string>().Select(c => Genres.GetValueOrDefault(c, c))],
                Date(product.Get("MarketProperties").Items().FirstOrDefault().Get("OriginalReleaseDate").Text()),
                null);
            return new GameData(info, Pick(images, 1200, "Poster", "BrandedKeyArt", "BoxArt"), Pick(images, 2560, "SuperHeroArt", "TitledHeroArt", "Screenshot"),
                StoreTitle: texts.Get("ProductTitle").Text());
        }
        catch (JsonException) { return null; }
    }

    private static string? Pick(List<JsonElement?> images, int widest, params string[] purposes)
    {
        var best = purposes.Select(p => images.Where(i => i.Get("ImagePurpose").Text() == p).MaxBy(i => i.Get("Width").Number() ?? 0)).FirstOrDefault(i => i is not null);
        if (best.Get("Uri").Text() is not { } uri || best.Get("Width").Number() is not { } width || width <= 0) return null;
        return $"{(uri.StartsWith("//", StringComparison.Ordinal) ? "https:" : "")}{uri}?w={Math.Min(widest, width)}&q=90&format=jpg";
    }

    private static IReadOnlyList<string> One(string? value) => value is null ? [] : [value];

    // Chi pubblica usa date come il 9998 per dire "non lo so".
    private static string? Date(string? text) =>
        DateTimeOffset.TryParse(text, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var date) && date.Year is > 1970 and < 2100
            ? $"{date.Day} {Months[date.Month - 1]} {date.Year}" : null;
}
