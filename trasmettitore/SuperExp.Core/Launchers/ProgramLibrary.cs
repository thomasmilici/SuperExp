using System.Text.RegularExpressions;
using SuperExp.Core.Sessions;
using SuperExp.Core.Steam;

namespace SuperExp.Core.Launchers;

/// <summary>
/// Giochi di Battle.net, Rockstar, Riot, Amazon e Americas Launcher. I primi quattro li registrano tra i programmi
/// di Windows e il comando per disinstallarli contiene l'identificativo con cui il launcher li avvia.
/// </summary>
public static partial class ProgramLibrary
{
    // Battle.net usa un nome per installare e un altro per avviare. Fonte: il plugin Battle.net di Playnite.
    private static readonly Dictionary<string, string> BattleNetCodes = new(StringComparer.OrdinalIgnoreCase)
    {
        ["wow"] = "WoW", ["diablo3"] = "D3", ["s2"] = "S2", ["s1"] = "S1", ["hs_beta"] = "WTCG", ["heroes"] = "Hero", ["prometheus"] = "Pro",
        ["viper"] = "VIPR", ["odin"] = "ODIN", ["w3"] = "W3", ["lazarus"] = "LAZR", ["zeus"] = "ZEUS", ["wlby"] = "WLBY", ["osi"] = "OSI",
        ["rtro"] = "RTRO", ["fore"] = "FORE", ["anbs"] = "ANBS", ["auks"] = "AUKS", ["fen"] = "Fen", ["fenris"] = "Fen", ["d1"] = "D1", ["w1r"] = "W1R",
        ["w2r"] = "W2R", ["w1"] = "W1", ["w2"] = "W2", ["gryphon"] = "GRY", ["aris"] = "ARIS", ["scorpio"] = "SCOR", ["arkansas"] = "ARK",
        ["libra"] = "LBRA", ["pinta"] = "PNTA", ["aqua"] = "AQUA",
    };

    public static IReadOnlyList<LauncherGame> Scan(IReadOnlyCollection<InstalledProgram> programs)
    {
        var battleNet = Client(programs, "Battle.net", "Battle.net.exe");
        var rockstar = Client(programs, "Rockstar Games Launcher", "Launcher.exe");
        var games = new Dictionary<string, LauncherGame>();
        foreach (var program in programs)
            if (program is { Name.Length: > 0, Uninstall: { } command } && PathRules.GameFolder(program.Folder) is { } folder
                && (BattleNet(command, program.Name, folder, battleNet) ?? Rockstar(command, program.Name, folder, rockstar)
                    ?? Riot(command, program.Name, folder) ?? Amazon(command, program.Name, folder) ?? Americas(program.Name, folder)) is { } game)
                games.TryAdd(game.Id, game);
        return [.. games.Values];
    }

    private static LauncherGame? BattleNet(string command, string title, string folder, string? client)
    {
        if (client is null || BattleNetCommand().Match(command) is not { Success: true } match) return null;
        var uid = match.Groups["id"].Value;
        // Un gioco più nuovo di questo elenco si vede comunque: si apre la sua pagina in Battle.net, dove premere Gioca.
        var code = BattleNetCodes.GetValueOrDefault(uid) ?? BattleNetCodes.GetValueOrDefault(Language().Replace(uid, ""));
        return new LauncherGame($"battlenet:{uid}", title, folder, client, code is null ? $"--game={uid}" : $"--exec=\"launch {code}\"", client);
    }

    private static LauncherGame? Rockstar(string command, string title, string folder, string? client) =>
        client is not null && RockstarCommand().Match(command) is { Success: true } match
            ? new LauncherGame($"rockstar:{match.Groups["id"].Value}", title, folder, client, $"-launchTitleInFolder \"{folder}\"") : null;

    private static LauncherGame? Riot(string command, string title, string folder) =>
        RiotCommand().Match(command) is { Success: true } match && File.Exists(match.Groups["client"].Value)
            ? new LauncherGame($"riot:{match.Groups["id"].Value}", title, folder, match.Groups["client"].Value,
                $"--launch-product={match.Groups["id"].Value} --launch-patchline={match.Groups["line"].Value}") : null;

    private static LauncherGame? Amazon(string command, string title, string folder) =>
        AmazonCommand().Match(command) is { Success: true } match
            ? new LauncherGame($"amazon:{match.Groups["id"].Value}", title, folder, $"amazon-games://play/{match.Groups["id"].Value}") : null;

    // GTA VI deve passare dal suo launcher. Solo la sottocartella game identifica il processo del gioco:
    // la cartella principale contiene anche il launcher e non deve farlo sembrare già avviato.
    private static LauncherGame? Americas(string title, string folder)
    {
        var launcher = Path.Combine(folder, "AmericasLauncher.exe");
        var gameFolder = Path.Combine(folder, "game");
        var artwork = new GameArtwork(Path.Combine(gameFolder, "xbs_logo_480.png"), Path.Combine(gameFolder, "xbs_splash.png"), Path.Combine(gameFolder, "xbs_logo_store.png"));
        // Con il runner Vodka il processo giocabile non è game_scarlett_master.exe e non sta nella cartella del gioco.
        var runtime = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "vodka-continued", "vodka-continued.exe");
        return File.Exists(launcher) && File.Exists(Path.Combine(gameFolder, "game_scarlett_master.exe"))
            ? new LauncherGame("americas:gta6", title, gameFolder, launcher, Artwork: artwork, RuntimeProgram: runtime) : null;
    }

    /// <summary>Il programma di un launcher, cercato tra quelli installati.</summary>
    internal static string? Client(IEnumerable<InstalledProgram> programs, string name, string file) =>
        programs.Where(p => string.Equals(p.Name, name, StringComparison.OrdinalIgnoreCase))
            .Select(p => PathRules.GameFolder(p.Folder?.Trim('"')) is { } folder ? Path.Combine(folder, file) : null).FirstOrDefault(File.Exists);

    [GeneratedRegex(@"Battle\.net.*--uid=""?(?<id>[A-Za-z0-9_]+)""?(\s|\z)", RegexOptions.IgnoreCase)]
    private static partial Regex BattleNetCommand();

    [GeneratedRegex(@"_(en|it|de|fr|es|pt|pl|ru|ko|zh)[a-z]{2}\z", RegexOptions.IgnoreCase)]
    private static partial Regex Language();

    [GeneratedRegex(@"(Launcher|uninstall)\.exe.+uninstall=(?<id>[A-Za-z0-9_]+)\s*\z", RegexOptions.IgnoreCase)]
    private static partial Regex RockstarCommand();

    [GeneratedRegex(@"\A""?(?<client>[^""]+RiotClientServices\.exe)""?\s.*--uninstall-product=(?<id>[A-Za-z0-9_]+)\s+--uninstall-patchline=(?<line>[A-Za-z0-9_]+)", RegexOptions.IgnoreCase)]
    private static partial Regex RiotCommand();

    [GeneratedRegex(@"Amazon Game Remover\.exe""?\s+-m\s+Game\s+-p\s+""?(?<id>[A-Za-z0-9.-]+)", RegexOptions.IgnoreCase)]
    private static partial Regex AmazonCommand();
}
