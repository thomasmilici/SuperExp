namespace SuperExp.Core.Steam;

/// <summary>Schede dei giochi conservate sul PC, per non chiederle a Steam a ogni avvio.</summary>
public sealed class SteamInfoCache(string file, Func<uint, CancellationToken, Task<GameInfo?>> fetch, Func<DateTimeOffset>? clock = null)
{
    private static readonly TimeSpan Fresh = TimeSpan.FromDays(30);
    private static readonly TimeSpan RetryMissing = TimeSpan.FromDays(1);

    private sealed record Entry(GameInfo? Info, DateTimeOffset At);

    private readonly Func<DateTimeOffset> _clock = clock ?? (() => DateTimeOffset.UtcNow);
    private readonly Dictionary<uint, Entry> _entries = JsonFile.Read<Dictionary<uint, Entry>>(file);

    public GameInfo? Get(uint appId) => _entries.GetValueOrDefault(appId)?.Info;

    /// <returns>Vero se ha interrogato la fonte: chi chiama può fare una pausa prima della prossima.</returns>
    public async Task<bool> RefreshAsync(uint appId, CancellationToken cancel = default)
    {
        var old = _entries.GetValueOrDefault(appId);
        if (old is not null && _clock() - old.At < (old.Info is null ? RetryMissing : Fresh)) return false;
        var info = await fetch(appId, cancel);
        _entries[appId] = new Entry(info ?? old?.Info, _clock());
        JsonFile.Write(file, _entries);
        return true;
    }
}
