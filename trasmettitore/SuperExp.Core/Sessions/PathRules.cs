namespace SuperExp.Core.Sessions;

public static class PathRules
{
    /// <summary>Vero se l'eseguibile sta dentro la cartella, senza confondere "Gioco" con "Gioco 2".</summary>
    public static bool IsInside(string? executable, string folder) =>
        executable is not null &&
        executable.StartsWith(folder.TrimEnd('\\', '/') + '\\', StringComparison.OrdinalIgnoreCase);

    /// <summary>
    /// La cartella di un gioco scritta in modo uniforme, oppure null se non c'è. Un intero disco non vale:
    /// ogni programma aperto sembrerebbe il gioco, e chiudendo il gioco si chiuderebbero tutti.
    /// </summary>
    public static string? GameFolder(string? path)
    {
        if (string.IsNullOrWhiteSpace(path) || !Path.IsPathFullyQualified(path)) return null;
        var full = Path.TrimEndingDirectorySeparator(Path.GetFullPath(path));
        return full != Path.GetPathRoot(full) && Directory.Exists(full) ? full : null;
    }
}
