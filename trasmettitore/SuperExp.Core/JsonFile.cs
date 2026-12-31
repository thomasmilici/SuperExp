using System.Text.Json;

namespace SuperExp.Core;

/// <summary>Piccoli dati su disco. Un file mancante o rovinato vale come vuoto, uno nuovo sostituisce il vecchio solo se completo.</summary>
public static class JsonFile
{
    public static T Read<T>(string file) where T : new()
    {
        try { return File.Exists(file) ? JsonSerializer.Deserialize<T>(File.ReadAllText(file)) ?? new T() : new T(); }
        catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException) { return new T(); }
    }

    public static void Write<T>(string file, T value)
    {
        var temporary = file + ".nuovo";
        File.WriteAllText(temporary, JsonSerializer.Serialize(value));
        File.Move(temporary, file, true);
    }
}
