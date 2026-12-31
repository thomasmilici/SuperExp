using System.Net;
using SuperExp.Core.Steam;

namespace SuperExp.Core.Tests;

public sealed class SteamStoreTests
{
    private const string Portal = """
        {"620":{"success":true,"data":{"type":"game","name":"Portal 2","developers":["Valve"],"publishers":["Valve"],
        "short_description":"L'&quot;Iniziativa&quot; &egrave; <b>ampliata</b>.","metacritic":{"score":95,"url":"https://www.metacritic.com/game/pc/portal-2"},
        "genres":[{"id":"1","description":"Azione"},{"id":"25","description":"Avventura"}],"release_date":{"coming_soon":false,"date":"18 apr 2011"}}}}
        """;

    [Fact]
    public void Legge_la_scheda_del_gioco()
    {
        var info = SteamStore.Parse(Portal, 620)!;
        Assert.Equal(["Valve"], info.Developers);
        Assert.Equal(["Valve"], info.Publishers);
        Assert.Equal(["Azione", "Avventura"], info.Genres);
        Assert.Equal("18 apr 2011", info.ReleaseDate);
        Assert.Equal(95, info.Metacritic);
    }

    [Fact]
    public void Ripulisce_la_descrizione_da_HTML() =>
        Assert.Equal("L'\"Iniziativa\" è ampliata.", SteamStore.Parse(Portal, 620)!.Description);

    [Fact]
    public void Senza_voto_Metacritic_non_inventa_un_valore()
    {
        var info = SteamStore.Parse("""{"10":{"success":true,"data":{"name":"X","developers":["Y"]}}}""", 10)!;
        Assert.Null(info.Metacritic);
        Assert.Null(info.ReleaseDate);
        Assert.Null(info.Description);
        Assert.Empty(info.Genres);
    }

    [Theory]
    [InlineData("""{"10":{"success":false}}""")]
    [InlineData("""{"20":{"success":true,"data":{}}}""")]
    [InlineData("null")]
    [InlineData("[]")]
    [InlineData("""{"10":{"success":true,"data":[]}}""")]
    [InlineData("<html>troppe richieste</html>")]
    [InlineData("")]
    public void Risposta_inutilizzabile_nessuna_scheda(string json) => Assert.Null(SteamStore.Parse(json, 10));

    [Theory]
    [InlineData("""{"score":"95"}""")]
    [InlineData("""{"score":0}""")]
    [InlineData("""{"score":950}""")]
    [InlineData("7")]
    public void Voto_non_valido_ignorato(string metacritic) =>
        Assert.Null(SteamStore.Parse("""{"10":{"success":true,"data":{"metacritic":VOTO}}}""".Replace("VOTO", metacritic), 10)!.Metacritic);

    [Fact]
    public async Task Chiede_la_scheda_in_italiano()
    {
        var web = new FakeWeb(HttpStatusCode.OK, Portal);
        Assert.Equal(95, (await new SteamStore(new HttpClient(web)).GetAsync(620))!.Metacritic);
        Assert.Equal("https://store.steampowered.com/api/appdetails?appids=620&l=italian", web.Asked);
    }

    [Fact]
    public async Task Errore_del_negozio_nessuna_scheda() =>
        Assert.Null(await new SteamStore(new HttpClient(new FakeWeb(HttpStatusCode.TooManyRequests, "null"))).GetAsync(620));

    [Fact]
    public async Task Senza_internet_nessuna_scheda() =>
        Assert.Null(await new SteamStore(new HttpClient(new FakeWeb(null, ""))).GetAsync(620));

    private sealed class FakeWeb(HttpStatusCode? status, string body) : HttpMessageHandler
    {
        public string? Asked { get; private set; }
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancel)
        {
            Asked = request.RequestUri!.ToString();
            return status is { } s
                ? Task.FromResult(new HttpResponseMessage(s) { Content = new StringContent(body) })
                : throw new HttpRequestException("rete assente");
        }
    }

    private const string Results = """{"items":[{"id":3365650,"name":"FINAL FANTASY VII REMAKE Original Soundtrack"},{"id":1462040,"name":"Final Fantasy® VII Remake Intergrade™"}]}""";

    [Theory]
    [InlineData("FINAL FANTASY VII REMAKE INTERGRADE", 1462040u)]
    [InlineData("FINAL FANTASY VII REMAKE", null)]
    [InlineData("®", null)]
    public void Trova_lo_stesso_gioco_solo_se_il_titolo_e_identico(string title, uint? expected) => Assert.Equal(expected, SteamStore.ParseSearch(Results, title));

    [Fact]
    public void Una_ricerca_rotta_non_trova_niente() => Assert.Null(SteamStore.ParseSearch("rotto", "x"));
}
