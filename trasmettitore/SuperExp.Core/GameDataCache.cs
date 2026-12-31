using SuperExp.Core.Steam;

namespace SuperExp.Core;

/// <summary>Dati trovati in rete per un gioco. Quello che la fonte non ha resta vuoto.</summary>
public sealed record GameData(GameInfo? Info, string? CoverUrl, string? HeroUrl);

/// <summary>Dati dei giochi conservati sul PC, per non chiederli ai negozi a ogni avvio.</summary>
public sealed class GameDataCache(string file, Func<DateTimeOffset>? clock = null)
{
    private static readonly TimeSpan Fresh = TimeSpan.FromDays(30);
    private static readonly TimeSpan RetryMissing = TimeSpan.FromDays(1);

    private sealed record Entry(GameData? Data, DateTimeOffset At, bool Complete);

    private readonly Func<DateTimeOffset> _clock = clock ?? (() => DateTimeOffset.UtcNow);
    private readonly Dictionary<string, Entry> _entries = JsonFile.Read<Dictionary<string, Entry>>(file);

    public GameData? Get(string id) => _entries.GetValueOrDefault(id)?.Data;

    /// <returns>Vero se ha interrogato la fonte: chi chiama può fare una pausa prima della prossima.</returns>
    public async Task<bool> RefreshAsync(string id, Func<CancellationToken, Task<GameData?>> fetch, CancellationToken cancel = default)
    {
        var old = _entries.GetValueOrDefault(id);
        if (old is not null && _clock() - old.At < (old.Complete ? Fresh : RetryMissing)) return false;
        var found = await fetch(cancel);
        var data = new GameData(found?.Info ?? old?.Data?.Info, found?.CoverUrl ?? old?.Data?.CoverUrl, found?.HeroUrl ?? old?.Data?.HeroUrl);
        _entries[id] = new Entry(data, _clock(), found is { Info: not null, CoverUrl: not null });
        JsonFile.Write(file, _entries);
        return true;
    }
}
