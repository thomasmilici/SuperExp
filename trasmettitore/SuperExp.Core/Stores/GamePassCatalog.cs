using System.Text.Json;
using System.Text.RegularExpressions;
using SuperExp.Core.Xbox;

namespace SuperExp.Core.Stores;

/// <summary>
/// I giochi per PC di Game Pass, compresi quelli di EA Play. L'elenco è pubblico e non chiede chiavi né accessi,
/// ma non è documentato: se qualcosa non torna il catalogo intero non vale, e resta quello di prima.
/// </summary>
/// <param name="pause">Attesa tra una richiesta e l'altra, per non affollare il negozio.</param>
public sealed partial class GamePassCatalog(HttpClient web, TimeSpan? pause = null)
{
    private const int Group = 20;
    private static readonly string[] Lists = ["fdd9e2a7-0fee-49f6-ad69-4354098401ff", "1d33fbb9-b895-4732-a8ca-a55c8b99fa2c"];

    private sealed record Product(StoreGame Game, IReadOnlyList<string> Contains);

    private readonly TimeSpan _pause = pause ?? TimeSpan.FromMilliseconds(300);

    public async Task<IReadOnlyList<StoreGame>?> GetAsync(CancellationToken cancel = default)
    {
        try
        {
            var ids = new List<string>();
            foreach (var list in Lists)
            {
                if (ParseList(await web.GetStringAsync($"https://catalog.gamepass.com/sigls/v2?id={list}&language=it-it&market=IT", cancel)) is not { } some) return null;
                ids.AddRange(some);
            }
            if (await ProductsAsync(ids, cancel) is not { } games) return null;
            // Un'edizione è spesso una raccolta: il pacchetto che si installa è quello del gioco che contiene.
            if (await ProductsAsync(games.Where(g => g.Game.Game is null).SelectMany(g => g.Contains), cancel) is not { } parts) return null;
            var inside = parts.Where(p => p.Game.Game is not null).ToDictionary(p => p.Game.Id, p => p.Game);
            return [.. games.Select(g => g.Game.Game is null && g.Contains.Select(c => inside.GetValueOrDefault(Id(c))).MaxBy(p => p?.Size ?? -1) is { } part
                ? g.Game with { Game = part.Game, Size = part.Size } : g.Game)];
        }
        catch (HttpRequestException) { return null; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return null; }
    }

    private async Task<List<Product>?> ProductsAsync(IEnumerable<string> ids, CancellationToken cancel)
    {
        var products = new List<Product>();
        foreach (var group in ids.Distinct().Chunk(Group))
        {
            await Task.Delay(_pause, cancel);
            if (Products(await web.GetStringAsync("https://displaycatalog.mp.microsoft.com/v7.0/products?market=IT&languages=it-IT&fieldsTemplate=Details"
                + $"&bigIds={string.Join(',', group)}", cancel)) is not { } some) return null;
            products.AddRange(some);
        }
        return products;
    }

    public static IReadOnlyList<string>? ParseList(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            var ids = ((JsonElement?)document.RootElement).Items().Select(i => i.Get("id").Text()).OfType<string>().Where(i => ProductId().IsMatch(i)).ToList();
            return ids.Count > 0 ? ids : null;
        }
        catch (JsonException) { return null; }
    }

    public static IReadOnlyList<StoreGame>? Parse(string json) => Products(json)?.Select(p => p.Game).ToList();

    private static List<Product>? Products(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            return [.. ((JsonElement?)document.RootElement).Get("Products").Items().Where(p => p.Get("ProductType").Text() == "Game").Select(Read).OfType<Product>()];
        }
        catch (JsonException) { return null; }
    }

    private static Product? Read(JsonElement? product)
    {
        var texts = product.Get("LocalizedProperties").Items().FirstOrDefault();
        if (product.Get("ProductId").Text() is not { } id || !ProductId().IsMatch(id) || texts.Get("ProductTitle").Text() is not { } title) return null;
        var contents = product.Get("DisplaySkuAvailabilities").Items().Select(s => s.Get("Sku").Get("Properties")).ToList();
        var size = contents.SelectMany(c => c.Get("Packages").Items())
            .Where(p => p.Get("PlatformDependencies").Items().Any(d => d.Get("PlatformName").Text() == "Windows.Desktop"))
            .Max(p => p.Get("MaxDownloadSizeInBytes").Long());
        var game = new StoreGame(Id(id), title, "launcher:xbox",
            product.Get("Properties").Get("PackageFamilyName").Text() is { } family ? $"xbox:{family}" : null,
            MicrosoftStore.Pick([.. texts.Get("Images").Items()], 480, "Poster", "BrandedKeyArt", "BoxArt"), size > 0 ? size : null, MicrosoftStore.Description(texts));
        return new Product(game, [.. contents.SelectMany(c => c.Get("BundledSkus").Items()).Select(b => b.Get("BigId").Text()).OfType<string>().Where(b => ProductId().IsMatch(b)).Distinct()]);
    }

    private static string Id(string product) => $"{StoreGame.Prefix}:xbox:{product}";

    [GeneratedRegex(@"\A[A-Z0-9]{12}\z")]
    private static partial Regex ProductId();
}
