using SuperExp.Core.Launchers;
using SuperExp.Core.Xbox;
using Windows.ApplicationModel;
using Windows.Management.Deployment;

namespace SuperExp.App;

/// <summary>Giochi dell'app Xbox: i pacchetti dell'utente che contengono la configurazione da gioco.</summary>
internal static class XboxLibrary
{
    /// <summary>C'è l'app Xbox, da cui si installano anche i giochi del Game Pass.</summary>
    public static bool HasApp => new PackageManager().FindPackagesForUser("", LauncherApps.Xbox.Package!).Any();

    /// <summary>Disinstalla un gioco per l'utente di questo PC. Windows non chiede altro: la conferma arriva da chi gioca.</summary>
    /// <returns>Il motivo, per il registro, se non è riuscito.</returns>
    public static async Task<string?> RemoveAsync(string id, CancellationToken cancel)
    {
        // Solo un gioco dell'elenco, mai un altro pacchetto di Windows.
        if (Scan().FirstOrDefault(g => g.Id == id) is not { } game) return "non è più installato";
        var manager = new PackageManager();
        foreach (var package in manager.FindPackagesForUser("", game.PackageFamily).ToList())
        {
            var result = await manager.RemovePackageAsync(package.Id.FullName).AsTask(cancel);
            if (result.ExtendedErrorCode is { } error) return error.Message;
        }
        return null;
    }

    public static IReadOnlyList<XboxGame> Scan()
    {
        var games = new List<XboxGame>();
        foreach (var package in new PackageManager().FindPackagesForUser(""))
        {
            try
            {
                if (package.IsFramework || package.IsResourcePackage || package.SignatureKind != PackageSignatureKind.Store
                    || !File.Exists(Path.Combine(package.InstalledPath, "MicrosoftGame.config")))
                    continue;
                if (package.GetAppListEntries() is { Count: > 0 } apps
                    && XboxGame.Create(apps[0].AppUserModelId, apps[0].DisplayInfo.DisplayName) is { } game)
                    games.Add(game);
            }
            catch (Exception e)
            {
                // Un pacchetto rovinato non deve nascondere gli altri.
                Log.Write($"Pacchetto saltato: {package.Id.FamilyName}: {e.Message}");
            }
        }
        return [.. games.OrderBy(g => g.Title, StringComparer.CurrentCultureIgnoreCase)];
    }
}
