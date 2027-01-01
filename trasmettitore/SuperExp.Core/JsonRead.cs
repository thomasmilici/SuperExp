using System.Text.Json;

namespace SuperExp.Core;

/// <summary>Lettura prudente di risposte non documentate: quello che manca o ha un'altra forma vale null.</summary>
internal static class JsonRead
{
    public static JsonElement? Get(this JsonElement? parent, string name) =>
        parent is { ValueKind: JsonValueKind.Object } p && p.TryGetProperty(name, out var value) ? value : null;

    public static IEnumerable<JsonElement?> Items(this JsonElement? list) =>
        list is { ValueKind: JsonValueKind.Array } l ? l.EnumerateArray().Select(i => (JsonElement?)i) : [];

    public static string? Text(this JsonElement? value) =>
        value is { ValueKind: JsonValueKind.String } v && v.GetString()?.Trim() is { Length: > 0 } text ? text : null;

    public static int? Number(this JsonElement? value) => value is { ValueKind: JsonValueKind.Number } v && v.TryGetInt32(out var n) ? n : null;

    public static long? Long(this JsonElement? value) => value is { ValueKind: JsonValueKind.Number } v && v.TryGetInt64(out var n) ? n : null;
}
