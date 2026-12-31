namespace SuperExp.Prova;

internal static class Log
{
    private static readonly string FilePath = CreatePath();

    private static string CreatePath()
    {
        var folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "SuperExp", "prova");
        Directory.CreateDirectory(folder);
        return Path.Combine(folder, $"{DateTime.Now:yyyyMMdd-HHmmss}-{Environment.ProcessId}.log");
    }

    public static void Write(string message)
    {
        Console.WriteLine(message);
        File.AppendAllText(FilePath, $"{DateTime.Now:HH:mm:ss.fff}  {message}{Environment.NewLine}");
    }
}
