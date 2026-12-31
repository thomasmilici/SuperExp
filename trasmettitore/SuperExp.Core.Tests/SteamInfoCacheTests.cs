using SuperExp.Core.Steam;

namespace SuperExp.Core.Tests;

public sealed class SteamInfoCacheTests : IDisposable
{
    private readonly string _file = Path.Combine(Path.GetTempPath(), Guid.NewGuid() + ".json");
    private DateTimeOffset _now = new(2026, 1, 1, 0, 0, 0, TimeSpan.Zero);
    private GameInfo? _answer = Info("prima");
    private int _calls;

    private static GameInfo Info(string text) => new(text, ["Studio"], [], ["Azione"], "1 gen 2026", 80);
    private SteamInfoCache Cache() => new(_file, (_, _) => { _calls++; return Task.FromResult(_answer); }, () => _now);
    public void Dispose() => File.Delete(_file);

    [Fact]
    public async Task Chiede_una_volta_sola_anche_dopo_un_riavvio()
    {
        Assert.True(await Cache().RefreshAsync(7));
        var again = Cache();
        Assert.Equal("prima", again.Get(7)?.Description);
        Assert.False(await again.RefreshAsync(7));
        Assert.Equal(1, _calls);
    }

    [Fact]
    public async Task Dopo_un_mese_aggiorna()
    {
        var cache = Cache();
        await cache.RefreshAsync(7);
        (_now, _answer) = (_now.AddDays(31), Info("dopo"));
        await cache.RefreshAsync(7);
        Assert.Equal("dopo", cache.Get(7)?.Description);
    }

    [Fact]
    public async Task Se_la_fonte_non_risponde_resta_la_scheda_vecchia()
    {
        var cache = Cache();
        await cache.RefreshAsync(7);
        (_now, _answer) = (_now.AddDays(31), null);
        await cache.RefreshAsync(7);
        Assert.Equal("prima", cache.Get(7)?.Description);
    }

    [Fact]
    public async Task Una_scheda_mancante_si_richiede_solo_il_giorno_dopo()
    {
        _answer = null;
        var cache = Cache();
        await cache.RefreshAsync(7);
        await cache.RefreshAsync(7);
        Assert.Equal(1, _calls);
        (_now, _answer) = (_now.AddDays(2), Info("arrivata"));
        await cache.RefreshAsync(7);
        Assert.Equal("arrivata", cache.Get(7)?.Description);
    }

    [Fact]
    public void Un_file_rovinato_vale_come_vuoto()
    {
        File.WriteAllText(_file, "{ rotto");
        Assert.Null(Cache().Get(7));
    }
}
