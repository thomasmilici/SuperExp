using System.Globalization;

namespace SuperExp.Core.Steam;

/// <summary>Gioco Steam installato. <see cref="InstallPath"/> resta sul PC e non va mai inviato al ricevitore.</summary>
public sealed record SteamGame(uint AppId, string Title, string InstallPath, DateTimeOffset? LastPlayedAt)
{
    public string Id => $"steam:{AppId}";
}

public static class SteamLibrary
{
    private const int FullyInstalled = 4;

    // Componenti condivisi che Steam elenca come se fossero giochi.
    private static readonly HashSet<uint> NotGames = [228980];

    public static IReadOnlyList<SteamGame> Scan(string steamRoot)
    {
        var games = new Dictionary<uint, SteamGame>();
        foreach (var library in LibraryFolders(steamRoot))
        {
            var apps = Path.Combine(library, "steamapps");
            if (!Directory.Exists(apps)) continue;
            foreach (var manifest in Directory.EnumerateFiles(apps, "appmanifest_*.acf"))
                if (ReadManifest(manifest, apps) is { } game)
                    games.TryAdd(game.AppId, game);
        }
        return [.. games.Values.OrderBy(g => g.Title, StringComparer.CurrentCultureIgnoreCase)];
    }

    private static IEnumerable<string> LibraryFolders(string steamRoot)
    {
        var folders = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { steamRoot };
        var node = TryParse(Path.Combine(steamRoot, "steamapps", "libraryfolders.vdf"))?["libraryfolders"];
        foreach (var entry in node?.Children.Values ?? [])
            if (entry["path"]?.Value is { Length: > 0 } path)
                folders.Add(path);
        return folders;
    }

    private static SteamGame? ReadManifest(string file, string apps)
    {
        var app = TryParse(file)?["AppState"];
        if (!uint.TryParse(app?["appid"]?.Value, NumberStyles.None, CultureInfo.InvariantCulture, out var id) || NotGames.Contains(id))
            return null;
        if (!int.TryParse(app!["StateFlags"]?.Value, out var flags) || (flags & FullyInstalled) == 0)
            return null;
        if (app["name"]?.Value is not { Length: > 0 } title || app["installdir"]?.Value is not { } dir || !IsFolderName(dir))
            return null;

        DateTimeOffset? lastPlayed = long.TryParse(app["LastPlayed"]?.Value, out var seconds) && seconds is > 0 and < 253402300800
            ? DateTimeOffset.FromUnixTimeSeconds(seconds)
            : null;
        return new SteamGame(id, title, Path.Combine(apps, "common", dir), lastPlayed);
    }

    private static bool IsFolderName(string name) =>
        name.Trim() is { Length: > 0 } and not ("." or "..") && name.IndexOfAny(['/', '\\', ':']) < 0;

    // Un file mancante, bloccato o rovinato riguarda solo sé stesso: gli altri giochi restano visibili.
    private static VdfNode? TryParse(string file)
    {
        try { return Vdf.Parse(File.ReadAllText(file)); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or FormatException) { return null; }
    }
}
