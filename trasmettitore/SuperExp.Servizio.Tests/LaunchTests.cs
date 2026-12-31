using SuperExp.Core.Steam;
using SuperExp.Servizio;

namespace SuperExp.Servizio.Tests;

public sealed class LaunchTests
{
    private DateTimeOffset _now = DateTimeOffset.UnixEpoch;
    private readonly LaunchDesk _desk;

    public LaunchTests()
    {
        var catalog = new Catalog();
        catalog.Replace([Game("steam:1"), Game("steam:2")]);
        _desk = new LaunchDesk(catalog, () => _now);
    }

    private static CatalogEntry Game(string id) => new(id, id, null, new GameArtwork(null, null, null), null);

    [Fact]
    public void Il_ponte_ritira_il_gioco_prenotato_una_volta_sola()
    {
        Assert.Equal(LaunchResult.Reserved, _desk.Reserve("steam:1"));
        Assert.Equal("steam:1", _desk.Take());
        Assert.Null(_desk.Take());
    }

    [Theory]
    [InlineData("steam:3")]
    [InlineData("calc.exe")]
    [InlineData("")]
    public void Un_gioco_fuori_catalogo_non_si_prenota(string id)
    {
        Assert.Equal(LaunchResult.UnknownGame, _desk.Reserve(id));
        Assert.Null(_desk.Take());
    }

    [Fact]
    public void La_prenotazione_scade_dopo_un_minuto()
    {
        _desk.Reserve("steam:1");
        _now += TimeSpan.FromMinutes(1);
        Assert.Null(_desk.Take());
    }

    [Fact]
    public void Con_un_gioco_aperto_si_puo_solo_riprendere_quello()
    {
        _desk.Running = "steam:1";
        Assert.Equal(LaunchResult.OtherGameRunning, _desk.Reserve("steam:2"));
        Assert.Equal(LaunchResult.Reserved, _desk.Reserve("steam:1"));
    }

    [Fact]
    public void L_ultima_scelta_sostituisce_la_precedente()
    {
        _desk.Reserve("steam:1");
        _desk.Reserve("steam:2");
        Assert.Equal("steam:2", _desk.Take());
    }
}
