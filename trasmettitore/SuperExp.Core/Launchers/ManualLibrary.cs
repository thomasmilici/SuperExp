using System.Security.Cryptography;
using System.Text;
using SuperExp.Core.Sessions;

namespace SuperExp.Core.Launchers;

/// <summary>Giochi, oppure launcher, scelti a mano su questo PC perché SuperExp non li conosce. Dalla rete non se ne possono aggiungere.</summary>
public sealed class ManualLibrary(string file, string prefix = "manuale")
{
    private sealed record Entry(string Title, string Program);

    private readonly Dictionary<string, Entry> _entries = JsonFile.Read<Dictionary<string, Entry>>(file);
    private readonly Lock _lock = new();

    /// <returns>I giochi il cui programma c'è ancora.</returns>
    public IReadOnlyList<LauncherGame> Scan()
    {
        lock (_lock)
            return [.. from e in _entries
                       where File.Exists(e.Value.Program)
                       let folder = PathRules.GameFolder(Path.GetDirectoryName(e.Value.Program))
                       where folder is not null
                       select new LauncherGame(e.Key, e.Value.Title, folder, e.Value.Program)];
    }

    public bool Has(string id)
    {
        lock (_lock) return _entries.ContainsKey(id);
    }

    /// <returns>L'identificativo, sempre uguale per lo stesso programma. Null se non è un gioco che si può seguire.</returns>
    public string? Add(string program, string title)
    {
        if (!string.Equals(Path.GetExtension(program), ".exe", StringComparison.OrdinalIgnoreCase) || !File.Exists(program)
            || PathRules.GameFolder(Path.GetDirectoryName(program)) is null || string.IsNullOrWhiteSpace(title)) return null;
        var id = $"{prefix}:" + Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(program.ToUpperInvariant())))[..16];
        Change(() => _entries.TryAdd(id, new Entry(title.Trim(), program)));
        return id;
    }

    public bool Rename(string id, string title) =>
        !string.IsNullOrWhiteSpace(title) && title.Length <= 200
        && Change(() => _entries.TryGetValue(id, out var old) && (_entries[id] = old with { Title = title.Trim() }) is not null);

    public bool Remove(string id) => Change(() => _entries.Remove(id));

    private bool Change(Func<bool> change)
    {
        lock (_lock)
        {
            if (!change()) return false;
            JsonFile.Write(file, _entries);
            return true;
        }
    }
}
