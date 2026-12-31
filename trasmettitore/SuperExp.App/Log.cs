namespace SuperExp.App;

/// <summary>Registro locale. Non ci vanno mai codici, token o contenuti ricevuti dalla rete.</summary>
internal static class Log
{
    private static readonly Lock Guard = new();
    private static readonly string FilePath = CreatePath();

    private static string CreatePath()
    {
        var folder = Path.Combine(AppFolders.Data, "registro");
        Directory.CreateDirectory(folder);
        foreach (var old in Directory.GetFiles(folder, "*.log").Where(f => File.GetLastWriteTime(f) < DateTime.Now.AddDays(-14)))
            try { File.Delete(old); } catch (IOException) { }
        return Path.Combine(folder, $"{DateTime.Now:yyyyMMdd-HHmmss}-{Environment.ProcessId}.log");
    }

    public static void Write(string message)
    {
        lock (Guard) File.AppendAllText(FilePath, $"{DateTime.Now:HH:mm:ss.fff}  {message}{Environment.NewLine}");
    }
}

internal static class AppFolders
{
    /// <summary>Dati di SuperExp, nella cartella riservata all'utente.</summary>
    public static string Data { get; } = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "SuperExp");
}
