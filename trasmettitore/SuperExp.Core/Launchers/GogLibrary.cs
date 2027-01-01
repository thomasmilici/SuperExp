using System.Text.Json;
using System.Text.RegularExpressions;
using SuperExp.Core.Sessions;

namespace SuperExp.Core.Launchers;

/// <summary>Giochi GOG, con o senza Galaxy. Ogni gioco descrive sé stesso in un file nella propria cartella.</summary>
public static partial class GogLibrary
{
    public static IReadOnlyList<LauncherGame> Scan(IReadOnlyCollection<InstalledProgram> programs)
    {
        var galaxy = ProgramLibrary.Client(programs, "GOG GALAXY", "GalaxyClient.exe");
        var games = new Dictionary<string, LauncherGame>();
        foreach (var program in programs)
            if (Key().Match(program.Key) is { Success: true } match && PathRules.GameFolder(program.Folder) is { } folder
                && Read(match.Groups["id"].Value, program.Name, folder, galaxy) is { } game)
                games.TryAdd(game.Id, game);
        return [.. games.Values];
    }

    private static LauncherGame? Read(string id, string? name, string folder, string? galaxy)
    {
        try
        {
            using var document = JsonDocument.Parse(File.ReadAllText(Path.Combine(folder, $"goggame-{id}.info")));
            JsonElement? info = document.RootElement;
            var task = info.Get("playTasks").Items().Where(t => t.Get("type").Text() == "FileTask")
                .OrderByDescending(t => t.Get("isPrimary") is { ValueKind: JsonValueKind.True }).FirstOrDefault();
            // Le aggiunte hanno un file come i giochi, ma niente da avviare o un altro gioco come base.
            if (task is null || info.Get("rootGameId").Text() is { } root && root != id || (info.Get("name").Text() ?? name) is not { Length: > 0 } title) return null;
            if (galaxy is not null) return new LauncherGame($"gog:{id}", title, folder, galaxy, $"/command=runGame /gameId={id} /path=\"{folder}\"");
            if (task.Get("path").Text() is not { } path) return null;
            var program = Path.GetFullPath(Path.Combine(folder, path.Replace('\\', Path.DirectorySeparatorChar)));
            return program.StartsWith(folder + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase) && File.Exists(program)
                ? new LauncherGame($"gog:{id}", title, folder, program, task.Get("arguments").Text() ?? "") : null;
        }
        catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException) { return null; }
    }

    [GeneratedRegex(@"\A(?<id>\d+)_is1\z")]
    private static partial Regex Key();
}
