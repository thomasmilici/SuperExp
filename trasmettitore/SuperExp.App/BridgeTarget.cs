using System.Diagnostics;
using SuperExp.Core;
using SuperExp.Core.Steam;
using SuperExp.Core.Xbox;

namespace SuperExp.App;

/// <summary>Come si avvia un gioco e come si riconoscono i suoi processi.</summary>
internal sealed record BridgeTarget(string Id, string Title, string? Hero, Func<CancellationToken, Task> Launch, Func<uint, bool> Owns)
{
    public static BridgeTarget From(SteamGame game, GameArtwork art) => new(
        game.Id, game.Title, art.Hero,
        _ => Start(new ProcessStartInfo($"steam://rungameid/{game.AppId}") { UseShellExecute = true }),
        pid => GameProbe.RunsFrom(pid, game.InstallPath));

    public static BridgeTarget From(XboxGame game, GameArtwork art) => new(
        game.Id, game.Title, art.Hero,
        _ => Start(new ProcessStartInfo("explorer.exe") { ArgumentList = { game.LaunchTarget } }),
        pid => GameProbe.BelongsTo(pid, game.PackageFamily));

    public static BridgeTarget From(LauncherGame game, GameArtwork art) => new(
        game.Id, game.Title, art.Hero,
        cancel => OpenAsync(game, cancel),
        pid => GameProbe.RunsFrom(pid, game.InstallPath));

    private static async Task OpenAsync(LauncherGame game, CancellationToken cancel)
    {
        if (game.Client is { } client && !IsReady(client))
        {
            Log.Write($"Apro prima {Path.GetFileName(client)}.");
            await Start(Command(client));
            for (var waited = 0; waited < 60 && !IsReady(client); waited++) await Task.Delay(1000, cancel);
            await Task.Delay(5000, cancel); // deve ancora collegarsi
        }
        await Start(Command(game.Open, game.Arguments));
    }

    // Battle.net è pronto quando ha aperto anche i processi delle sue pagine. Fonte: il plugin Battle.net di Playnite.
    private static bool IsReady(string client)
    {
        var processes = Process.GetProcessesByName(Path.GetFileNameWithoutExtension(client));
        foreach (var process in processes) process.Dispose();
        return processes.Length >= 5;
    }

    // Molti giochi cercano i propri file nella cartella da cui partono.
    private static ProcessStartInfo Command(string open, string arguments = "") =>
        new(open, arguments) { UseShellExecute = true, WorkingDirectory = File.Exists(open) ? Path.GetDirectoryName(open) : "" };

    private static Task Start(ProcessStartInfo command)
    {
        Process.Start(command)?.Dispose();
        return Task.CompletedTask;
    }
}
