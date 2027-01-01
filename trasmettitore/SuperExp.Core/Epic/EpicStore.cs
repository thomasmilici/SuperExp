using System.Text.Json;
using System.Text.RegularExpressions;
using SuperExp.Core.Steam;

namespace SuperExp.Core.Epic;

/// <summary>
/// Schede e immagini dei giochi Epic, cercate con il loro identificativo. Gli indirizzi delle immagini sono già sul PC, nel catalogo del launcher;
/// i testi no, perché in quello vecchio le lettere accentate sono perse. Nessuna chiave, ma niente di questo è documentato: ogni problema vale "dato mancante".
/// </summary>
/// <param name="catalogs">I cataloghi che i launcher di Epic tengono sul PC: vale il primo che conosce il gioco.</param>
public sealed partial class EpicStore(HttpClient web, params string[] catalogs)
{
    private const string Root = "https://store-content-ipv4.ak.epicgames.com/api/";

    // Il negozio mescola generi e caratteristiche ("multigiocatore"): qui contano solo i generi.
    private static readonly Dictionary<string, string> Genres = new()
    {
        ["ACTION"] = "Azione", ["ADVENTURE"] = "Avventura", ["CARD_GAME"] = "Carte", ["CASUAL"] = "Passatempo", ["CITY_BUILDER"] = "Gestionale",
        ["FIGHTING"] = "Combattimento", ["HORROR"] = "Horror", ["INDIE"] = "Indie", ["MOBA"] = "MOBA", ["MUSIC"] = "Musica", ["PARTY"] = "Party",
        ["PLATFORMER"] = "Piattaforme", ["PUZZLE"] = "Rompicapo", ["RACING"] = "Corse", ["ROGUE_LITE"] = "Roguelite", ["RPG"] = "Gioco di ruolo",
        ["SHOOTER"] = "Sparatutto", ["SIMULATION"] = "Simulazione", ["SPORTS"] = "Sport", ["STEALTH"] = "Furtività", ["STRATEGY"] = "Strategia",
        ["SURVIVAL"] = "Sopravvivenza", ["TRIVIA"] = "Quiz",
    };

    public async Task<GameData?> GetAsync(string space, string itemId, CancellationToken cancel = default)
    {
        var (cover, hero) = LocalImages(itemId);
        var (info, home) = await PageAsync(space, cancel);
        return info is null && (cover ?? home ?? hero) is null ? null : new GameData(info, cover ?? home, hero);
    }

    private (string? Cover, string? Hero) LocalImages(string itemId)
    {
        var images = catalogs.Select(c => new EpicCatalog(c).Find(itemId)).FirstOrDefault(i => i is not null).Get("keyImages").Items().ToList();
        return (Url("DieselGameBoxTall"), Url("DieselGameBox"));

        string? Url(string type) => images.FirstOrDefault(i => i.Get("type").Text() == type).Get("url").Text();
    }

    private async Task<(GameInfo? Info, string? Image)> PageAsync(string space, CancellationToken cancel)
    {
        try
        {
            using var names = JsonDocument.Parse(await web.GetStringAsync(Root + "content/productmapping", cancel));
            if (((JsonElement?)names.RootElement).Get(space).Text() is not { } page || !PageName().IsMatch(page)) return default;
            using var product = JsonDocument.Parse(await web.GetStringAsync($"{Root}it/content/products/{page}", cancel));
            var home = ((JsonElement?)product.RootElement).Get("pages").Items().FirstOrDefault(p => p.Get("type").Text() == "productHome").Get("data");
            var about = home.Get("about");
            if (about is null) return default;
            var info = new GameInfo(
                about.Get("shortDescription").Text(),
                One(about.Get("developerAttribution").Text()),
                One(about.Get("publisherAttribution").Text()),
                [.. home.Get("meta").Get("tags").Items().Select(t => Genres.GetValueOrDefault(t.Text() ?? "")).OfType<string>()],
                StoreDate.Write(home.Get("meta").Get("releaseDate").Text()),
                null);
            return (info, about.Get("image").Get("src").Text());
        }
        catch (Exception e) when (e is HttpRequestException or JsonException) { return default; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return default; }
    }

    private static IReadOnlyList<string> One(string? value) => value is null ? [] : [value];

    [GeneratedRegex(@"\A[a-z0-9-]+\z", RegexOptions.IgnoreCase)]
    private static partial Regex PageName();
}
