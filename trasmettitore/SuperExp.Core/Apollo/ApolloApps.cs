using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace SuperExp.Core.Apollo;

/// <summary>Aggiunge l'unica voce che serve a SuperExp nell'elenco di Apollo, senza toccare le altre.</summary>
public static class ApolloApps
{
    public const string EntryName = "SuperExp";

    private static readonly JsonSerializerOptions Format = new() { WriteIndented = true, Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    /// <returns>Il nuovo contenuto del file, oppure null se la voce è già giusta.</returns>
    /// <exception cref="FormatException">Il file non ha la forma attesa: meglio non scriverci.</exception>
    public static string? AddSuperExp(string json, string bridgeCommand)
    {
        var root = Read(json);
        var apps = (JsonArray)root["apps"]!;
        var entry = Find(apps);
        var before = entry?.DeepClone();
        if (entry is null) apps.Add((JsonNode)(entry = new JsonObject { ["name"] = EntryName }));

        // Senza identificativo Apollo scarta l'elenco e lo riscrive da capo.
        entry["uuid"] ??= Guid.NewGuid().ToString().ToUpperInvariant();
        entry["cmd"] = bridgeCommand;
        // La sessione finisce quando finisce il ponte, senza aspettare i programmi che ha aperto.
        entry["auto-detach"] = false;
        entry["wait-all"] = false;
        // Quando la TV si scollega Apollo toglie lo schermo virtuale e torna quello del PC. Con una semplice pausa resterebbe acceso solo
        // il primo, e Apollo non si accorgerebbe nemmeno che il gioco è finito. Il gioco non si chiude: non è un processo del ponte.
        entry["terminate-on-pause"] = true;
        entry["virtual-display"] = true;
        entry["elevated"] = false;
        entry["allow-client-commands"] = false;
        return JsonNode.DeepEquals(before, entry) ? null : root.ToJsonString(Format);
    }

    /// <summary>Vero se Apollo ha già la voce con questo ponte.</summary>
    public static bool HasSuperExp(string json, string bridgeCommand)
    {
        try { return AddSuperExp(json, bridgeCommand) is null; }
        catch (FormatException) { return false; }
    }

    private static JsonObject Read(string json)
    {
        try
        {
            if (JsonNode.Parse(json) is JsonObject root && root["apps"] is JsonArray) return root;
        }
        catch (JsonException) { }
        throw new FormatException("L'elenco delle applicazioni di Apollo non ha la forma attesa.");
    }

    private static JsonObject? Find(JsonArray apps) =>
        apps.OfType<JsonObject>().FirstOrDefault(a => a["name"] is JsonValue v && v.TryGetValue<string>(out var name) && name == EntryName);
}
