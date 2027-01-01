using Microsoft.Win32;

namespace SuperExp.App;

/// <summary>Dove gli altri launcher scrivono che cosa hanno installato.</summary>
internal static class LauncherFolders
{
    private const string Uninstall = @"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall";

    private static readonly string EpicData =
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "Epic", "EpicGamesLauncher", "Data");

    public static string EpicManifests { get; } = Path.Combine(EpicData, "Manifests");
    public static string EpicCatalog { get; } = Path.Combine(EpicData, "Catalog", "catcache.bin");

    /// <summary>Cartelle dei giochi che l'app EA ha installato: il loro programma di disinstallazione è sempre quello di EA.</summary>
    public static IReadOnlyList<string?> Ea()
    {
        var folders = new List<string?>();
        foreach (var view in (RegistryView[])[RegistryView.Registry64, RegistryView.Registry32])
        {
            using var machine = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, view);
            using var programs = machine.OpenSubKey(Uninstall);
            foreach (var name in programs?.GetSubKeyNames() ?? [])
            {
                using var program = programs!.OpenSubKey(name);
                if (program?.GetValue("UninstallString") is string command && command.Contains(@"\EAInstaller\", StringComparison.OrdinalIgnoreCase))
                    folders.Add(program.GetValue("InstallLocation") as string);
            }
        }
        return folders;
    }
}
