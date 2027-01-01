using System.Text.Json;

namespace SuperExp.Core.Epic;

/// <summary>
/// Giochi installati dal launcher di Epic riscritto nel 2026, che al primo avvio prende con sé quelli del vecchio e ne cancella l'elenco.
/// Il suo è un registro: ogni riga sostituisce le precedenti della stessa installazione. Il titolo non c'è e si cerca nel catalogo.
/// </summary>
public static class EpicInstallations
{
    /// <param name="data">Cartella dei dati del launcher. Contiene anche le chiavi di accesso, che qui non si leggono.</param>
    public static IReadOnlyList<EpicGame> Scan(string data)
    {
        var last = new Dictionary<string, JsonElement?>();
        foreach (var line in Lines(Path.Combine(data, "installations.jsonl")))
            if (Parse(line) is var entry && EpicLibrary.Name(entry, "installationId") is { } id)
                last[id] = entry;
        if (last.Count == 0) return [];
        var catalog = new EpicCatalog(Path.Combine(data, "cache", "prod", "catalog-cache.json"));
        return [.. last.Select(e => Read(e.Key, e.Value, catalog, data)).OfType<EpicGame>().DistinctBy(g => g.Id)];
    }

    private static EpicGame? Read(string id, JsonElement? entry, EpicCatalog catalog, string data)
    {
        if (entry.Get("deleted") is { ValueKind: JsonValueKind.True } || entry.Get("parentInstallationId").Text() is not null) return null;
        // Durante un aggiornamento l'installazione torna "non completa", ma la versione di prima è ancora lì.
        if (entry.Get("complete") is not { ValueKind: JsonValueKind.True } && entry.Get("version").Text() is null) return null;
        if (EpicLibrary.Name(entry, "artifactId") is not { } app || app.StartsWith("UE_", StringComparison.Ordinal)) return null;
        if (EpicLibrary.Name(entry, "itemId") is not { } item) return null;

        var known = catalog.Find(item);
        var old = Parse(Text(Path.Combine(data, "import-scan", "v1-items", $"{id}.item"))); // quello che il vecchio launcher ne sapeva
        var kinds = (known.Get("categories") is { } categories ? ((JsonElement?)categories).Items().Select(c => c.Get("path").Text())
            : old.Get("AppCategories").Items().Select(c => c.Text())).ToHashSet();
        if (kinds.Count > 0 && !EpicLibrary.IsGame(kinds)) return null;
        var folder = entry.Get("dir").Text();
        return EpicLibrary.Game(app, known.Get("title").Text() ?? old.Get("DisplayName").Text() ?? Path.GetFileName(folder?.TrimEnd('\\', '/')), folder,
            EpicLibrary.Name(entry, "namespace"), item);
    }

    // Il launcher riscrive il registro a ogni avvio, e intanto tiene accanto la copia di prima.
    private static string[] Lines(string file) => (Text(file) ?? Text(file + ".prev") ?? "").Split('\n', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);

    private static string? Text(string file)
    {
        try { return SharedFile.Read(file); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return null; }
    }

    private static JsonElement? Parse(string? text)
    {
        if (text is null) return null;
        try
        {
            using var document = JsonDocument.Parse(text);
            return document.RootElement.Clone();
        }
        catch (JsonException) { return null; }
    }
}
