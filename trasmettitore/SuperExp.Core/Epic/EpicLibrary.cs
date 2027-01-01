using System.Text.Json;
using System.Text.RegularExpressions;
using SuperExp.Core.Sessions;

namespace SuperExp.Core.Epic;

/// <param name="Namespace">Con <paramref name="ItemId"/>, identifica il gioco nel negozio Epic.</param>
public sealed record EpicGame(string App, string Title, string InstallPath, string Namespace, string ItemId)
    : LauncherGame($"epic:{App}", Title, InstallPath, $"com.epicgames.launcher://apps/{Namespace}%3A{ItemId}%3A{App}?action=launch&silent=true");

/// <summary>Giochi installati dal launcher di Epic, uno per file .item.</summary>
public static partial class EpicLibrary
{
    public static IReadOnlyList<EpicGame> Scan(string manifests)
    {
        var games = new Dictionary<string, EpicGame>();
        if (Directory.Exists(manifests))
            foreach (var file in Directory.EnumerateFiles(manifests, "*.item"))
                if (Read(file) is { } game)
                    games.TryAdd(game.Id, game);
        return [.. games.Values];
    }

    private static EpicGame? Read(string file)
    {
        try
        {
            using var document = JsonDocument.Parse(File.ReadAllText(file));
            JsonElement? item = document.RootElement;
            var kinds = item.Get("AppCategories").Items().Select(c => c.Text()).ToHashSet();
            // Un'aggiunta si tiene solo se si gioca da sola; motori e plugin di Unreal non sono giochi.
            if (!kinds.Contains("games") && !kinds.Contains("addons/launchable") || kinds.Contains("addons") && !kinds.Contains("addons/launchable")) return null;
            if (item.Get("bIsIncompleteInstall") is { ValueKind: JsonValueKind.True }) return null;
            if (Name(item, "AppName") is not { } app || Name(item, "CatalogNamespace") is not { } space || Name(item, "CatalogItemId") is not { } id) return null;
            return item.Get("DisplayName").Text() is { } title && PathRules.GameFolder(item.Get("InstallLocation").Text()) is { } folder
                ? new EpicGame(app, title, folder, space, id) : null;
        }
        catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException) { return null; }
    }

    private static string? Name(JsonElement? item, string field) => item.Get(field).Text() is { } text && Plain().IsMatch(text) ? text : null;

    [GeneratedRegex(@"\A[A-Za-z0-9._-]+\z")]
    private static partial Regex Plain();
}
