using System.Security.Cryptography;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace SuperExp.Core.Apollo;

/// <summary>
/// Cambia la password di Apollo per chi non la ricorda, lasciando com'è il resto del suo file.
/// Il comando "--creds" di Apollo 0.4.6 non si usa: riscrive tutto come testo, e al riavvio i dispositivi già
/// abbinati perderebbero i loro permessi.
/// </summary>
public static partial class ApolloPassword
{
    /// <summary>Una password nuova, già pronta nella forma in cui Apollo la conserva. Dall'impronta non si torna alla password.</summary>
    public static (ApolloLogin Login, string Salt, string Seal) Create()
    {
        var login = new ApolloLogin(ApolloWeb.OwnName, RandomNumberGenerator.GetHexString(24, lowercase: true));
        var salt = RandomNumberGenerator.GetHexString(16);
        return (login, salt, Seal(login.Password, salt));
    }

    /// <summary>L'impronta come la scrive Apollo: SHA-256 di password e sale, dall'ultimo byte al primo.</summary>
    public static string Seal(string password, string salt)
    {
        var hash = SHA256.HashData(Encoding.UTF8.GetBytes(password + salt));
        Array.Reverse(hash);
        return Convert.ToHexString(hash);
    }

    /// <exception cref="FormatException">I valori non hanno la forma attesa, o il file non è di Apollo.</exception>
    public static string Replace(string state, string salt, string seal)
    {
        if (!Salt().IsMatch(salt) || !Hash().IsMatch(seal)) throw new FormatException("Password nuova non valida.");
        JsonObject? root;
        try { root = JsonNode.Parse(state) as JsonObject; }
        catch (JsonException e) { throw new FormatException("Il file di Apollo non si legge.", e); }
        if (root is null) throw new FormatException("Il file di Apollo non si legge.");
        (root["username"], root["salt"], root["password"]) = (ApolloWeb.OwnName, salt, seal);
        return root.ToJsonString(Written);
    }

    /// <summary>Il file in cui Apollo tiene la password: di solito è lo stesso dei dispositivi abbinati.</summary>
    /// <param name="settings">Il contenuto di sunshine.conf.</param>
    /// <param name="folder">La cartella di sunshine.conf, da cui partono i percorsi relativi.</param>
    public static string FileIn(string settings, string folder)
    {
        string? Value(string key) => Line().Matches(settings).FirstOrDefault(m => m.Groups[1].Value == key)?.Groups[2].Value.Trim() is { Length: > 0 } v ? v : null;
        return Path.Combine(folder, Value("credentials_file") ?? Value("file_state") ?? "sunshine_state.json");
    }

    private static readonly JsonSerializerOptions Written = new() { WriteIndented = true, Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    [GeneratedRegex(@"\A[0-9A-F]{16}\z")]
    private static partial Regex Salt();

    [GeneratedRegex(@"\A[0-9A-F]{64}\z")]
    private static partial Regex Hash();

    [GeneratedRegex(@"^[ \t]*(\w+)[ \t]*=([^#\r\n]+)", RegexOptions.Multiline)]
    private static partial Regex Line();
}
