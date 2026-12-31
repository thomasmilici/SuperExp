using System.Text;

namespace SuperExp.Core.Steam;

/// <summary>Nodo di un file VDF di Steam: ha un valore oppure dei figli.</summary>
public sealed class VdfNode
{
    private readonly Dictionary<string, VdfNode> _children = new(StringComparer.OrdinalIgnoreCase);

    public string? Value { get; init; }
    public IReadOnlyDictionary<string, VdfNode> Children => _children;
    public VdfNode? this[string key] => _children.GetValueOrDefault(key);

    internal void Set(string key, VdfNode node) => _children[key] = node;
}

public static class Vdf
{
    public static VdfNode Parse(string text)
    {
        var pos = 0;
        return ParseObject(text, ref pos, isRoot: true);
    }

    private static VdfNode ParseObject(string text, ref int pos, bool isRoot)
    {
        var node = new VdfNode();
        while (true)
        {
            SkipBlanks(text, ref pos);
            if (pos >= text.Length)
                return isRoot ? node : throw new FormatException("VDF: manca una parentesi chiusa.");
            if (text[pos] == '}')
            {
                if (isRoot) throw new FormatException("VDF: parentesi chiusa di troppo.");
                pos++;
                return node;
            }

            var key = ReadString(text, ref pos);
            SkipBlanks(text, ref pos);
            if (pos >= text.Length) throw new FormatException($"VDF: manca il valore di \"{key}\".");
            if (text[pos] == '{')
            {
                pos++;
                node.Set(key, ParseObject(text, ref pos, isRoot: false));
            }
            else
            {
                node.Set(key, new VdfNode { Value = ReadString(text, ref pos) });
            }
        }
    }

    private static string ReadString(string text, ref int pos)
    {
        if (text[pos] != '"') throw new FormatException($"VDF: attese virgolette alla posizione {pos}.");
        var result = new StringBuilder();
        for (pos++; pos < text.Length; pos++)
        {
            var c = text[pos];
            if (c == '"')
            {
                pos++;
                return result.ToString();
            }
            if (c == '\\' && pos + 1 < text.Length)
            {
                c = text[++pos] switch { 'n' => '\n', 't' => '\t', var other => other };
            }
            result.Append(c);
        }
        throw new FormatException("VDF: testo senza virgolette di chiusura.");
    }

    private static void SkipBlanks(string text, ref int pos)
    {
        while (pos < text.Length)
        {
            if (char.IsWhiteSpace(text[pos]) || text[pos] == '\uFEFF') pos++;
            else if (text[pos] == '/' && pos + 1 < text.Length && text[pos + 1] == '/')
                while (pos < text.Length && text[pos] != '\n') pos++;
            else return;
        }
    }
}
