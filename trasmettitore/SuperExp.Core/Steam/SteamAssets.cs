using System.Text.Json;

namespace SuperExp.Core.Steam;

/// <summary>Locandine grandi di Steam: quelle sul PC spesso sono di soli 300x450 punti. Nessuna chiave, indirizzo non documentato.</summary>
public sealed class SteamAssets(HttpClient web)
{
    private const string Root = "https://shared.steamstatic.com/store_item_assets/";

    public async Task<(string? Cover, string? Hero)> GetAsync(uint appId, CancellationToken cancel = default)
    {
        var question = $$$"""{"ids":[{"appid":{{{appId}}}}],"context":{"language":"italian","country_code":"IT"},"data_request":{"include_assets":true}}""";
        try
        {
            return Parse(await web.GetStringAsync($"https://api.steampowered.com/IStoreBrowseService/GetItems/v1?input_json={Uri.EscapeDataString(question)}", cancel));
        }
        catch (HttpRequestException) { return default; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return default; }
    }

    public static (string? Cover, string? Hero) Parse(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            var assets = ((JsonElement?)document.RootElement).Get("response").Get("store_items").Items().FirstOrDefault().Get("assets");
            return assets.Get("asset_url_format").Text() is not { } format ? default : (Find("library_capsule"), Find("library_hero"));

            string? Find(string name) => (assets.Get(name + "_2x").Text() ?? assets.Get(name).Text()) is { } file ? Root + format.Replace("${FILENAME}", file) : null;
        }
        catch (JsonException) { return default; }
    }
}
