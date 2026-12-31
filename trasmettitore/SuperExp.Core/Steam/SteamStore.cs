using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace SuperExp.Core.Steam;

/// <summary>Informazioni pubbliche su un gioco. I dati che la fonte non ha restano vuoti: non si inventano.</summary>
public sealed record GameInfo(
    string? Description,
    IReadOnlyList<string> Developers,
    IReadOnlyList<string> Publishers,
    IReadOnlyList<string> Genres,
    string? ReleaseDate,
    int? Metacritic);

/// <summary>
/// Schede del negozio Steam: nessuna chiave, ma l'indirizzo non è documentato da Valve e può cambiare.
/// Ogni problema vale "nessuna scheda": il gioco resta visibile e avviabile.
/// </summary>
public sealed partial class SteamStore(HttpClient web)
{
    public async Task<GameInfo?> GetAsync(uint appId, CancellationToken cancel = default)
    {
        try
        {
            using var reply = await web.GetAsync($"https://store.steampowered.com/api/appdetails?appids={appId}&l=italian", cancel);
            return reply.IsSuccessStatusCode ? Parse(await reply.Content.ReadAsStringAsync(cancel), appId) : null;
        }
        catch (HttpRequestException) { return null; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return null; } // tempo scaduto
    }

    public static GameInfo? Parse(string json, uint appId)
    {
        try
        {
            using var document = JsonDocument.Parse(json);
            if (Get(document.RootElement, appId.ToString()) is not { } entry
                || Get(entry, "success") is not { ValueKind: JsonValueKind.True }
                || Get(entry, "data") is not { ValueKind: JsonValueKind.Object } data)
                return null;

            return new GameInfo(
                PlainText(Text(Get(data, "short_description"))),
                Texts(Get(data, "developers")),
                Texts(Get(data, "publishers")),
                [.. Items(Get(data, "genres")).Select(g => Text(Get(g, "description"))).OfType<string>()],
                Text(Get(Get(data, "release_date"), "date")),
                Score(Get(Get(data, "metacritic"), "score")));
        }
        catch (JsonException) { return null; }
    }

    private static JsonElement? Get(JsonElement? parent, string name) =>
        parent is { ValueKind: JsonValueKind.Object } p && p.TryGetProperty(name, out var value) ? value : null;

    private static IEnumerable<JsonElement> Items(JsonElement? list) =>
        list is { ValueKind: JsonValueKind.Array } l ? l.EnumerateArray() : [];

    private static string? Text(JsonElement? value) =>
        value is { ValueKind: JsonValueKind.String } v && v.GetString()?.Trim() is { Length: > 0 } text ? text : null;

    private static IReadOnlyList<string> Texts(JsonElement? list) => [.. Items(list).Select(i => Text(i)).OfType<string>()];

    private static int? Score(JsonElement? value) =>
        value is { ValueKind: JsonValueKind.Number } v && v.TryGetInt32(out var score) && score is >= 1 and <= 100 ? score : null;

    private static string? PlainText(string? html) =>
        html is null ? null : WebUtility.HtmlDecode(Tags().Replace(html, ""));

    [GeneratedRegex("<[^>]*>")]
    private static partial Regex Tags();
}
