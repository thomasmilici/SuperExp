namespace SuperExp.Core.Stores;

/// <summary>Gli elenchi dei negozi, conservati sul PC: se un negozio non risponde resta quello di prima.</summary>
public sealed class StoreShelf(string file, Func<DateTimeOffset>? clock = null)
{
    private static readonly TimeSpan Fresh = TimeSpan.FromDays(1);
    private static readonly TimeSpan Retry = TimeSpan.FromHours(1);

    private sealed record Shelf(IReadOnlyList<StoreGame> Games, DateTimeOffset Next);

    private readonly Func<DateTimeOffset> _clock = clock ?? (() => DateTimeOffset.UtcNow);
    private readonly Dictionary<string, Shelf> _shelves = JsonFile.Read<Dictionary<string, Shelf>>(file);

    public IEnumerable<StoreGame> Games => _shelves.Values.SelectMany(s => s.Games);

    /// <returns>Vero se è arrivato un elenco nuovo.</returns>
    public async Task<bool> RefreshAsync(string source, Func<CancellationToken, Task<IReadOnlyList<StoreGame>?>> fetch, CancellationToken cancel = default)
    {
        var old = _shelves.GetValueOrDefault(source);
        if (old is not null && _clock() < old.Next) return false;
        var found = await fetch(cancel);
        _shelves[source] = new Shelf(found ?? old?.Games ?? [], _clock() + (found is null ? Retry : Fresh));
        JsonFile.Write(file, _shelves);
        return found is not null;
    }

    public void Forget(string source)
    {
        if (_shelves.Remove(source)) JsonFile.Write(file, _shelves);
    }
}
