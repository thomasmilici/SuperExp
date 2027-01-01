namespace SuperExp.Core;

/// <summary>Legge i file che un altro programma tiene aperti e riscrive, senza mai impedirglielo.</summary>
internal static class SharedFile
{
    public static string Read(string file)
    {
        using var reader = new StreamReader(new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete));
        return reader.ReadToEnd();
    }
}
