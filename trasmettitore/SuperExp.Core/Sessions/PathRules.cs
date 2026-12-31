namespace SuperExp.Core.Sessions;

public static class PathRules
{
    /// <summary>Vero se l'eseguibile sta dentro la cartella, senza confondere "Gioco" con "Gioco 2".</summary>
    public static bool IsInside(string? executable, string folder) =>
        executable is not null &&
        executable.StartsWith(folder.TrimEnd('\\', '/') + '\\', StringComparison.OrdinalIgnoreCase);
}
