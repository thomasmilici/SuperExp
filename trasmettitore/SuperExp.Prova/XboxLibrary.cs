using SuperExp.Core.Xbox;
using Windows.ApplicationModel;
using Windows.Management.Deployment;

namespace SuperExp.Prova;

/// <summary>Giochi dell'app Xbox: i pacchetti dell'utente che contengono la configurazione da gioco.</summary>
internal static class XboxLibrary
{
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
