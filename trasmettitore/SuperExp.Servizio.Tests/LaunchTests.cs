using SuperExp.Core.Steam;
using SuperExp.Core.Stores;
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
        catalog.Launchers = [new LauncherCard("launcher:steam", "Steam", true)];
        catalog.ReplaceStore([new StoreGame("negozio:steam:7", "Sette", "launcher:steam", "steam:7"), new StoreGame("negozio:xbox:9A", "Nove", "launcher:xbox", null)]);
        _desk = new LaunchDesk(catalog, () => _now);
    }

    private static CatalogEntry Game(string id) => new(id, id, null, new GameArtwork(null, null, null), null);

    [Fact]
    public void Il_ponte_ritira_il_gioco_prenotato_una_volta_sola()
    {
        Assert.Equal(LaunchResult.Reserved, _desk.Reserve("steam:1"));
        Assert.Equal(new Reservation("steam:1", null), _desk.Take());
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
        Assert.Equal(new Reservation("steam:2", null), _desk.Take());
    }

    [Fact]
    public void Un_launcher_si_apre_da_solo_o_sulla_pagina_di_un_gioco()
    {
        Assert.Equal(LaunchResult.Reserved, _desk.Reserve("launcher:steam"));
        Assert.Equal(new Reservation("launcher:steam", null), _desk.Take());
        Assert.Equal(LaunchResult.Reserved, _desk.Reserve("launcher:steam", "steam:2"));
        Assert.Equal(new Reservation("launcher:steam", "steam:2"), _desk.Take());
    }

    [Fact]
    public void Un_gioco_del_catalogo_si_installa_dal_suo_launcher()
    {
        Assert.Equal(LaunchResult.Reserved, _desk.Reserve("launcher:steam", "negozio:steam:7"));
        Assert.Equal(new Reservation("launcher:steam", "negozio:steam:7"), _desk.Take());
    }

    [Theory]
    [InlineData("launcher:epic", null)]
    [InlineData("launcher:steam", "negozio:xbox:9A")]
    [InlineData("negozio:steam:7", null)]
    [InlineData("launcher:steam", "steam:3")]
    [InlineData("launcher:steam", "620 & calc.exe")]
    public void Un_launcher_che_non_c_e_o_un_gioco_ignoto_non_si_aprono(string id, string? game)
    {
        Assert.Equal(LaunchResult.UnknownGame, _desk.Reserve(id, game));
        Assert.Null(_desk.Take());
    }
}
