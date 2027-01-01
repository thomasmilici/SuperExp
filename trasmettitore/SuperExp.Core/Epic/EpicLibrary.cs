using System.Text.Json;
using System.Text.RegularExpressions;
using SuperExp.Core.Sessions;

namespace SuperExp.Core.Epic;

/// <param name="Namespace">Con <paramref name="ItemId"/>, identifica il gioco nel negozio Epic.</param>
public sealed record EpicGame(string App, string Title, string InstallPath, string Namespace, string ItemId)
    : LauncherGame($"epic:{App}", Title, InstallPath, $"com.epicgames.launcher://apps/{Namespace}%3A{ItemId}%3A{App}?action=launch&silent=true");

/// <summary>Giochi installati dal launcher di Epic usato fino al 2026, uno per file .item. Per quello nuovo c'è <see cref="EpicInstallations"/>.</summary>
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
            if (!IsGame(item.Get("AppCategories").Items().Select(c => c.Text()).ToHashSet())) return null;
            if (item.Get("bIsIncompleteInstall") is { ValueKind: JsonValueKind.True }) return null;
            return Game(Name(item, "AppName"), item.Get("DisplayName").Text(), item.Get("InstallLocation").Text(), Name(item, "CatalogNamespace"), Name(item, "CatalogItemId"));
        }
        catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException) { return null; }
    }

    // Un'aggiunta si tiene solo se si gioca da sola; motori e plugin di Unreal non sono giochi.
    internal static bool IsGame(HashSet<string?> kinds) => kinds.Contains("addons/launchable") || kinds.Contains("games") && !kinds.Contains("addons");

    /// <returns>Null se manca qualcosa, o se la cartella non c'è.</returns>
    internal static EpicGame? Game(string? app, string? title, string? folder, string? space, string? id) =>
        app is not null && title is not null && space is not null && id is not null && PathRules.GameFolder(folder) is { } path ? new EpicGame(app, title, path, space, id) : null;

    /// <returns>Null se contiene caratteri che cambierebbero il comando di avvio.</returns>
    internal static string? Name(JsonElement? item, string field) => item.Get(field).Text() is { } text && Plain().IsMatch(text) ? text : null;

    [GeneratedRegex(@"\A[A-Za-z0-9._-]+\z")]
    private static partial Regex Plain();
}
