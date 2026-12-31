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
            var entry = ((JsonElement?)document.RootElement).Get(appId.ToString());
            if (entry.Get("success") is not { ValueKind: JsonValueKind.True } || entry.Get("data") is not { ValueKind: JsonValueKind.Object } found) return null;
            JsonElement? data = found;

            return new GameInfo(
                PlainText(data.Get("short_description").Text()),
                Texts(data.Get("developers")),
                Texts(data.Get("publishers")),
                [.. data.Get("genres").Items().Select(g => g.Get("description").Text()).OfType<string>()],
                data.Get("release_date").Get("date").Text(),
                data.Get("metacritic").Get("score").Number() is >= 1 and <= 100 and var score ? score : null);
        }
        catch (JsonException) { return null; }
    }

    private static IReadOnlyList<string> Texts(JsonElement? list) => [.. list.Items().Select(i => i.Text()).OfType<string>()];

    private static string? PlainText(string? html) =>
        html is null ? null : WebUtility.HtmlDecode(Tags().Replace(html, ""));

    [GeneratedRegex("<[^>]*>")]
    private static partial Regex Tags();
}
