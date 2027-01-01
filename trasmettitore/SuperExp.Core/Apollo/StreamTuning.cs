using System.Text.RegularExpressions;

namespace SuperExp.Core.Apollo;

public enum EncoderEffort { Fast, Balanced, Accurate }

/// <summary>Le scelte che valgono sul PC e non dentro Moonlight. Null lascia il valore che Apollo aveva prima di SuperExp.</summary>
/// <param name="LossProtection">Pacchetti in più ogni cento, per ricostruire quelli persi dalla rete.</param>
/// <param name="MaxMbps">Banda da non superare, qualunque cosa chieda il dispositivo.</param>
public sealed record StreamTuning(int? LossProtection = null, int? MaxMbps = null, EncoderEffort? Encoder = null)
{
    public bool IsValid =>
        LossProtection is null or >= 5 and <= 80 && MaxMbps is null or >= 5 and <= 500 && (Encoder is null || Enum.IsDefined(Encoder.Value));
}

/// <summary>Il file di impostazioni di Apollo, una riga "chiave = valore" per volta. Si toccano solo le chiavi qui sotto.</summary>
public static partial class ApolloConfig
{
    public const string LossProtection = "fec_percentage", MaxBitrate = "max_bitrate", Nvidia = "nvenc_preset", Intel = "qsv_preset", Amd = "amd_quality";

    public static IReadOnlyList<string> Keys { get; } = [LossProtection, MaxBitrate, Nvidia, Intel, Amd];

    /// <summary>
    /// Che cosa manca perché Apollo segua queste scelte: chiave e valore, oppure null per togliere la riga.
    /// Vuoto se è già tutto a posto.
    /// </summary>
    /// <param name="original">Il file com'era prima di SuperExp, se è mai stato cambiato.</param>
    public static IReadOnlyDictionary<string, string?> Changes(string current, string? original, StreamTuning tuning)
    {
        var now = Read(current);
        var before = Read(original ?? current);
        var changes = new Dictionary<string, string?>();
        foreach (var key in Keys)
        {
            var wanted = Value(key, tuning) ?? before.GetValueOrDefault(key);
            if (wanted != now.GetValueOrDefault(key)) changes[key] = wanted;
        }
        return changes;
    }

    private static string? Value(string key, StreamTuning t) => key switch
    {
        LossProtection => t.LossProtection?.ToString(),
        MaxBitrate => (t.MaxMbps * 1000)?.ToString(),
        // I tre produttori hanno scale diverse: Apollo legge solo quella della scheda che sta usando.
        Nvidia => t.Encoder switch { EncoderEffort.Fast => "1", EncoderEffort.Balanced => "3", EncoderEffort.Accurate => "5", _ => null },
        Intel => t.Encoder switch { EncoderEffort.Fast => "veryfast", EncoderEffort.Balanced => "medium", EncoderEffort.Accurate => "slower", _ => null },
        Amd => t.Encoder switch { EncoderEffort.Fast => "speed", EncoderEffort.Balanced => "balanced", EncoderEffort.Accurate => "quality", _ => null },
        _ => null,
    };

    // Se una chiave è ripetuta Apollo tiene la prima.
    private static Dictionary<string, string> Read(string text)
    {
        var values = new Dictionary<string, string>();
        foreach (Match line in Line().Matches(text))
            if (Keys.Contains(line.Groups[1].Value)) values.TryAdd(line.Groups[1].Value, line.Groups[2].Value.Trim());
        return values;
    }

    [GeneratedRegex(@"^[ \t]*(\w+)[ \t]*=([^#\r\n]+)", RegexOptions.Multiline)]
    private static partial Regex Line();
}
