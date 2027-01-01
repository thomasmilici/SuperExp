using System.Text.RegularExpressions;
using SuperExp.Core.Sessions;
using SuperExp.Core.Stores;

namespace SuperExp.Core.Launchers;

/// <summary>Il programma di un negozio, da aprire sulla TV per sfogliare, installare e disinstallare.</summary>
/// <param name="Folder">Cartella dei suoi programmi.</param>
/// <param name="Package">Per le app di Windows, la famiglia del pacchetto al posto della cartella.</param>
/// <param name="UsesPad">Si usa già con il controller: niente puntatore, finché non lo chiede chi gioca.</param>
public sealed record LauncherApp(string Id, string Name, string Open, string? Folder, string? Package = null, bool UsesPad = false)
{
    // Steam, Ubisoft e GOG di norma tengono i giochi dentro la propria cartella.
    private static readonly string[] GameFolders = ["steamapps", "games", "game"];

    public bool Owns(string? program) =>
        Folder is not null && PathRules.IsInside(program, Folder) && !GameFolders.Any(g => PathRules.IsInside(program, $"{Folder}\\{g}"));
}

/// <summary>I launcher installati su questo PC.</summary>
public static partial class LauncherApps
{
    public const string Prefix = "launcher";

    public static readonly LauncherApp Xbox =
        new("launcher:xbox", "Xbox e Game Pass", @"shell:AppsFolder\Microsoft.GamingApp_8wekyb3d8bbwe!Microsoft.Xbox.App", null, "Microsoft.GamingApp_8wekyb3d8bbwe", UsesPad: true);

    /// <param name="Schemes">Indirizzi che il launcher registra in Windows: è la traccia più sicura.</param>
    /// <param name="Program">Il suo nome tra i programmi installati, per chi non registra indirizzi.</param>
    private sealed record Known(string Key, string Name, string[] Schemes, string Program, string File, string? Open = null);

    private static readonly Known[] All =
    [
        new("steam", "Steam", ["steam"], "Steam", "steam.exe", "steam://open/bigpicture"),
        new("epic", "Epic Games", ["com.epicgames.launcher"], "Epic Games Launcher", "EpicGamesLauncher.exe"),
        new("ea", "EA", ["origin2", "link2ea"], "EA app", "EALauncher.exe"),
        new("ubisoft", "Ubisoft Connect", ["uplay"], "Ubisoft Connect", "UbisoftConnect.exe"),
        new("gog", "GOG Galaxy", ["goggalaxy"], "GOG GALAXY", "GalaxyClient.exe"),
        new("battlenet", "Battle.net", ["battlenet"], "Battle.net", "Battle.net.exe"),
        new("rockstar", "Rockstar Games", ["rockstar"], "Rockstar Games Launcher", "Launcher.exe"),
        new("riot", "Riot Games", ["riotclient"], "Riot Client", "RiotClientServices.exe"),
        new("amazon", "Amazon Games", ["amazon-games"], "Amazon Games", "Amazon Games.exe"),
        new("americas", "Americas Launcher", [], "Grand Theft Auto VI", "AmericasLauncher.exe"),
        new("itch", "itch.io", ["itch"], "itch", "itch.exe"),
    ];

    /// <param name="handler">Il comando che Windows esegue per un indirizzo, se c'è.</param>
    public static IReadOnlyList<LauncherApp> Find(Func<string, string?> handler, IReadOnlyCollection<InstalledProgram> programs)
    {
        var found = new List<LauncherApp>();
        foreach (var known in All)
        {
            var program = known.Schemes.Select(s => Executable(handler(s))).FirstOrDefault(p => p is not null)
                ?? ProgramLibrary.Client(programs, known.Program, known.File)
                ?? programs.Select(p => Executable(p.Uninstall)).FirstOrDefault(p => string.Equals(Path.GetFileName(p), known.File, StringComparison.OrdinalIgnoreCase));
            if (program is not null && PathRules.GameFolder(Path.GetDirectoryName(program)) is { } folder)
                found.Add(new LauncherApp($"{Prefix}:{known.Key}", known.Name, known.Open ?? program, folder, UsesPad: known.Open is not null));
        }
        return found;
    }

    /// <summary>I launcher scelti a mano su questo PC.</summary>
    public static IEnumerable<LauncherApp> From(IEnumerable<LauncherGame> programs) => programs.Select(p => new LauncherApp(p.Id, p.Title, p.Open, p.InstallPath));

    /// <summary>Il launcher da cui viene un gioco, che può anche non esserci.</summary>
    public static string Of(string gameId) => $"{Prefix}:{gameId.Split(':')[0]}";

    /// <summary>
    /// Indirizzo che porta all'installazione di un gioco del negozio, o alla disinstallazione di uno già sul PC,
    /// per i launcher che ne hanno uno. Chiede sempre conferma il launcher.
    /// </summary>
    public static string? Page(string gameId) => gameId.Split(':', 2) switch
    {
        [StoreGame.Prefix, var game] => game.Split(':', 2) switch
        {
            ["steam", var id] => $"steam://install/{id}",
            ["xbox", var id] => $"msxbox://game/?productId={id}",
            _ => null,
        },
        ["steam", var id] => $"steam://uninstall/{id}",
        ["gog", var id] => $"goggalaxy://openGameView/{id}",
        _ => null,
    };

    // Alcuni scrivono il percorso senza virgolette, anche se contiene spazi.
    private static string? Executable(string? command) =>
        command is not null && ExecutableIn().Match(command) is { Success: true } match && File.Exists(match.Groups["file"].Value) ? match.Groups["file"].Value : null;

    [GeneratedRegex(@"\A\s*""?(?<file>[^""]+?\.exe)(?=[\s""]|\z)", RegexOptions.IgnoreCase)]
    private static partial Regex ExecutableIn();
}
