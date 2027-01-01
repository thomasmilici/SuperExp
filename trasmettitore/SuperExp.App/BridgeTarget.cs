using System.Diagnostics;
using SuperExp.Core;
using SuperExp.Core.Steam;
using SuperExp.Core.Xbox;

namespace SuperExp.App;

/// <summary>Come si avvia un gioco e come si riconoscono i suoi processi.</summary>
internal sealed record BridgeTarget(string Id, string Title, string? Hero, Func<ProcessStartInfo> Launch, Func<uint, bool> Owns)
{
    public static BridgeTarget From(SteamGame game, GameArtwork art) => new(
        game.Id, game.Title, art.Hero,
        () => new ProcessStartInfo($"steam://rungameid/{game.AppId}") { UseShellExecute = true },
        pid => GameProbe.RunsFrom(pid, game.InstallPath));

    public static BridgeTarget From(XboxGame game, GameArtwork art) => new(
        game.Id, game.Title, art.Hero,
        () => new ProcessStartInfo("explorer.exe") { ArgumentList = { game.LaunchTarget } },
        pid => GameProbe.BelongsTo(pid, game.PackageFamily));

    public static BridgeTarget From(LauncherGame game, GameArtwork art) => new(
        game.Id, game.Title, art.Hero,
        () => new ProcessStartInfo(game.LaunchUri) { UseShellExecute = true },
        pid => GameProbe.RunsFrom(pid, game.InstallPath));
}
