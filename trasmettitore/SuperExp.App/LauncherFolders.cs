using Microsoft.Win32;
using SuperExp.Core.Launchers;

namespace SuperExp.App;

/// <summary>Dove i launcher scrivono che cosa hanno installato.</summary>
internal static class LauncherFolders
{
    private const string Uninstall = @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall";

    private static readonly string EpicData =
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Epic", "EpicGamesLauncher", "Data");

    public static string EpicManifests { get; } = Path.Combine(EpicData, "Manifests");

    /// <summary>I dati del launcher di Epic riscritto nel 2026, che sostituisce l'altro.</summary>
    public static string EpicInstallations { get; } = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "com.epicgames.eglv2");

    /// <summary>Dal più nuovo.</summary>
    public static string[] EpicCatalogs { get; } =
        [Path.Combine(EpicInstallations, "cache", "prod", "catalog-cache.json"), Path.Combine(EpicData, "Catalog", "catcache.bin")];

    public static IReadOnlyList<InstalledProgram> Programs() =>
    [
        .. Programs(RegistryHive.LocalMachine, RegistryView.Registry64, Uninstall),
        .. Programs(RegistryHive.LocalMachine, RegistryView.Registry32, Uninstall),
        .. Programs(RegistryHive.CurrentUser, RegistryView.Registry64, Uninstall),
        .. Programs(RegistryHive.CurrentUser, RegistryView.Registry64, Uninstall + @"\AmazonGames"), // Amazon tiene i suoi un livello più sotto
    ];

    /// <summary>Il comando che Windows esegue per gli indirizzi di un launcher.</summary>
    public static string? Handler(string scheme)
    {
        try { return Registry.GetValue($@"HKEY_CLASSES_ROOT\{scheme}\shell\open\command", null, null) as string; }
        catch (Exception e) when (e is IOException or System.Security.SecurityException) { return null; }
    }

    public static IReadOnlyList<(string Number, string? Folder)> Ubisoft() => Read(RegistryHive.LocalMachine, RegistryView.Registry32,
        @"SOFTWARE\Ubisoft\Launcher\Installs", (name, key) => (name, key.GetValue("InstallDir") as string));

    private static List<InstalledProgram> Programs(RegistryHive hive, RegistryView view, string path) => Read(hive, view, path, (name, key) => new InstalledProgram(
        name, key.GetValue("DisplayName") as string, key.GetValue("Publisher") as string, key.GetValue("InstallLocation") as string, key.GetValue("UninstallString") as string));

    private static List<T> Read<T>(RegistryHive hive, RegistryView view, string path, Func<string, RegistryKey, T> read)
    {
        var found = new List<T>();
        using var root = RegistryKey.OpenBaseKey(hive, view);
        using var parent = root.OpenSubKey(path);
        foreach (var name in parent?.GetSubKeyNames() ?? [])
            try
            {
                using var key = parent!.OpenSubKey(name);
                if (key is not null) found.Add(read(name, key));
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Security.SecurityException) { } // una voce illeggibile non nasconde le altre
        return found;
    }
}
