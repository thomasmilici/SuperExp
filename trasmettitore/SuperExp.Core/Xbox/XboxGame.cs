using System.Text.RegularExpressions;

namespace SuperExp.Core.Xbox;

/// <summary>
/// Gioco installato dall'app Xbox. La cartella cambia a ogni aggiornamento e può essere un collegamento:
/// per riconoscere il gioco si usa la famiglia del pacchetto, che resta uguale.
/// </summary>
public sealed partial record XboxGame
{
    public string PackageFamily { get; }
    public string Title { get; }
    public string LaunchTarget { get; }
    public string Id => $"xbox:{PackageFamily}";

    private XboxGame(string family, string title, string launchTarget) =>
        (PackageFamily, Title, LaunchTarget) = (family, title, launchTarget);

    /// <param name="appUserModelId">Identificativo letto da Windows, mai dal ricevitore: famiglia!applicazione.</param>
    public static XboxGame? Create(string appUserModelId, string title) =>
        AppUserModelId().Match(appUserModelId) is { Success: true } match && !string.IsNullOrWhiteSpace(title)
            ? new XboxGame(match.Groups["family"].Value, title.Trim(), $@"shell:AppsFolder\{appUserModelId}")
            : null;

    [GeneratedRegex(@"\A(?<family>[A-Za-z0-9.-]+_[a-z0-9]{13})![A-Za-z0-9._-]+\z")]
    private static partial Regex AppUserModelId();
}
