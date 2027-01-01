using SuperExp.Core.Sessions;

namespace SuperExp.Core.Launchers;

/// <summary>Giochi di Ubisoft Connect: un numero e una cartella per ogni gioco. Il titolo sta tra i programmi di Windows.</summary>
public static class UbisoftLibrary
{
    public static IReadOnlyList<LauncherGame> Scan(IEnumerable<(string Number, string? Folder)> installs, IReadOnlyCollection<InstalledProgram> programs) =>
    [
        .. from install in installs
           where install.Number.Length > 0 && install.Number.All(char.IsAsciiDigit)
           let folder = PathRules.GameFolder(install.Folder)
           where folder is not null
           let title = programs.FirstOrDefault(p => p.Key == $"Uplay Install {install.Number}")?.Name
           select new LauncherGame($"ubisoft:{install.Number}", string.IsNullOrWhiteSpace(title) ? Path.GetFileName(folder) : title.Trim(), folder, $"uplay://launch/{install.Number}/0"),
    ];
}
