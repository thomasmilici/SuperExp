using System.Diagnostics;
using SuperExp.Core.Steam;
using SuperExp.Core.Xbox;

namespace SuperExp.Prova;

/// <summary>Quello che serve al ponte: come si avvia il gioco e come si riconoscono i suoi processi.</summary>
internal sealed record BridgeTarget(string Title, Func<ProcessStartInfo> Launch, Func<uint, bool> Owns)
{
    public static BridgeTarget From(SteamGame game) => new(
        game.Title,
        () => new ProcessStartInfo($"steam://rungameid/{game.AppId}") { UseShellExecute = true },
        pid => GameProbe.RunsFrom(pid, game.InstallPath));

    public static BridgeTarget From(XboxGame game) => new(
        game.Title,
        () => new ProcessStartInfo("explorer.exe") { ArgumentList = { game.LaunchTarget } },
        pid => GameProbe.BelongsTo(pid, game.PackageFamily));
}
