using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;
using SuperExp.Core.Steam;

namespace SuperExp.Core.Stores;

/// <summary>
/// I giochi che un account Steam possiede, chiesti con la chiave personale di chi gioca. È la via ufficiale di Steam:
/// non serve la password. La chiave però permette anche altro, come annullare scambi: qui si usa solo per questa domanda.
/// </summary>
public sealed partial class SteamOwned(HttpClient web)
{
    public async Task<IReadOnlyList<StoreGame>?> GetAsync(string key, ulong account, CancellationToken cancel = default)
    {
        try
        {
            return Parse(await web.GetStringAsync("https://api.steampowered.com/IPlayerService/GetOwnedGames/v1/"
                + $"?key={key}&steamid={account}&include_appinfo=true&include_played_free_games=true", cancel));
        }
        catch (HttpRequestException) { return null; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return null; }
    }

    public static IReadOnlyList<StoreGame>? Parse(string json)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            if (((JsonElement?)document.RootElement).Get("response").Get("games") is not { ValueKind: JsonValueKind.Array } games) return null;
            return [.. ((JsonElement?)games).Items().Select(g => g.Get("appid").Number() is > 0 and var id && g.Get("name").Text() is { } name
                ? new StoreGame($"{StoreGame.Prefix}:steam:{id}", name, "launcher:steam", $"steam:{id}") : null).OfType<StoreGame>()];
        }
        catch (JsonException) { return null; }
    }

    /// <returns>La chiave nella forma che Steam si aspetta, oppure niente.</returns>
    public static string? Key(string text) => text.Trim().ToUpperInvariant() is var key && KeyShape().IsMatch(key) ? key : null;

    /// <param name="users">Il contenuto di config/loginusers.vdf, nella cartella di Steam.</param>
    /// <returns>L'ultimo account entrato in Steam su questo PC.</returns>
    public static ulong? Account(string users)
    {
        try
        {
            var all = Vdf.Parse(users)["users"]?.Children ?? new Dictionary<string, VdfNode>();
            var last = all.Where(u => u.Value["MostRecent"]?.Value == "1").Select(u => u.Key).FirstOrDefault() ?? (all.Count == 1 ? all.Keys.Single() : null);
            return ulong.TryParse(last, NumberStyles.None, CultureInfo.InvariantCulture, out var id) ? id : null;
        }
        catch (FormatException) { return null; }
    }

    [GeneratedRegex(@"\A[0-9A-F]{32}\z")]
    private static partial Regex KeyShape();
}
