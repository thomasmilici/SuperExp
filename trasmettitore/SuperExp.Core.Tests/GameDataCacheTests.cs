using SuperExp.Core.Steam;

namespace SuperExp.Core.Tests;

public sealed class GameDataCacheTests : IDisposable
{
    private readonly string _file = Path.Combine(Path.GetTempPath(), Guid.NewGuid() + ".json");
    private DateTimeOffset _now = new(2026, 1, 1, 0, 0, 0, TimeSpan.Zero);
    private GameData? _answer = Data("prima");
    private int _calls;

    private static GameData Data(string text) => new(new GameInfo(text, ["Studio"], [], ["Azione"], "1 gen 2026", 80), $"https://esempio/{text}.jpg", null);
    private GameDataCache Cache() => new(_file, () => _now);
    private Task<bool> Refresh(GameDataCache cache) => cache.RefreshAsync("xbox:a", _ => { _calls++; return Task.FromResult(_answer); });
    public void Dispose() => File.Delete(_file);

    [Fact]
    public async Task Chiede_una_volta_sola_anche_dopo_un_riavvio()
    {
        Assert.True(await Refresh(Cache()));
        var again = Cache();
        Assert.Equal("prima", again.Get("xbox:a")?.Info?.Description);
        Assert.Equal("https://esempio/prima.jpg", again.Get("xbox:a")?.CoverUrl);
        Assert.False(await Refresh(again));
        Assert.Equal(1, _calls);
    }

    [Fact]
    public async Task Dopo_un_mese_aggiorna()
    {
        var cache = Cache();
        await Refresh(cache);
        (_now, _answer) = (_now.AddDays(31), Data("dopo"));
        await Refresh(cache);
        Assert.Equal("dopo", cache.Get("xbox:a")?.Info?.Description);
    }

    [Fact]
    public async Task Se_la_fonte_non_risponde_restano_i_dati_vecchi()
    {
        var cache = Cache();
        await Refresh(cache);
        (_now, _answer) = (_now.AddDays(31), null);
        await Refresh(cache);
        Assert.Equal("prima", cache.Get("xbox:a")?.Info?.Description);
    }

    [Fact]
    public async Task Dati_mancanti_o_a_meta_si_richiedono_il_giorno_dopo()
    {
        var cache = Cache();
        foreach (var partial in new GameData?[] { null, new(null, "https://esempio/a.jpg", null), new(Data("x").Info, null, null) })
        {
            (_calls, _answer) = (0, partial);
            _now = _now.AddDays(2);
            await Refresh(cache);
            await Refresh(cache);
            Assert.Equal(1, _calls);
        }
    }

    [Fact]
    public async Task Una_risposta_a_meta_non_cancella_quello_che_c_era()
    {
        var cache = Cache();
        await Refresh(cache);
        (_now, _answer) = (_now.AddDays(31), new GameData(Data("dopo").Info, null, null));
        await Refresh(cache);
        Assert.Equal(("dopo", "https://esempio/prima.jpg"), (cache.Get("xbox:a")?.Info?.Description, cache.Get("xbox:a")?.CoverUrl));
    }

    [Fact]
    public void Un_file_rovinato_vale_come_vuoto()
    {
        File.WriteAllText(_file, "{ rotto");
        Assert.Null(Cache().Get("xbox:a"));
    }
}
