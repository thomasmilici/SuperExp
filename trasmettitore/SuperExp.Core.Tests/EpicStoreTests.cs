using System.Net;
using System.Text;
using SuperExp.Core.Epic;

namespace SuperExp.Core.Tests;

public sealed class EpicStoreTests : IDisposable
{
    private const string Catalog = """
        [{"id":"altro","namespace":"x","keyImages":[]},
         {"id":"4fe7","namespace":"fn","title":"Isola","keyImages":[
          {"type":"DieselGameBoxTall","url":"https://cdn1.epicgames.com/item/fn/alta","width":1200,"height":1600},
          {"type":"DieselGameBox","url":"https://cdn1.epicgames.com/item/fn/larga","width":2560,"height":1440}]}]
        """;
    private const string Product = """
        {"namespace":"fn","pages":[
         {"type":"addon","data":{"about":{"shortDescription":"Un'aggiunta"}}},
         {"type":"productHome","data":{"about":{"shortDescription":" C'è sempre qualcosa di nuovo. ","developerAttribution":"Studio","publisherAttribution":"Editore","image":{"src":"https://cdn2.unrealengine.com/casa.jpg"}},
          "meta":{"releaseDate":"2017-07-25T04:00:00.000Z","tags":["SHOOTER","MULTIPLAYER","RPG"]}}}]}
        """;

    private readonly string _file = Path.Combine(Directory.CreateTempSubdirectory("superexp").FullName, "catcache.bin");
    public void Dispose() => Directory.Delete(Path.GetDirectoryName(_file)!, true);

    private void Write(string json) => File.WriteAllText(_file, Convert.ToBase64String(Encoding.UTF8.GetBytes(json)));

    private static HttpClient Web(params (string End, string Body)[] pages) => new(new FakeWeb(pages));

    private static readonly (string, string)[] Online = [("/productmapping", """{"fn":"isola"}"""), ("/it/content/products/isola", Product)];

    [Fact]
    public async Task Unisce_le_immagini_sul_PC_e_la_scheda_del_negozio()
    {
        Write(Catalog);
        var data = (await new EpicStore(Web(Online), _file).GetAsync("fn", "4fe7"))!;
        Assert.Equal("https://cdn1.epicgames.com/item/fn/alta", data.CoverUrl);
        Assert.Equal("https://cdn1.epicgames.com/item/fn/larga", data.HeroUrl);
        Assert.Equal("C'è sempre qualcosa di nuovo.", data.Info!.Description);
        Assert.Equal(["Studio"], data.Info.Developers);
        Assert.Equal(["Editore"], data.Info.Publishers);
        Assert.Equal(["Sparatutto", "Gioco di ruolo"], data.Info.Genres);
        Assert.Equal("25 lug 2017", data.Info.ReleaseDate);
        Assert.Null(data.Info.Metacritic);
    }

    [Fact]
    public async Task Legge_le_immagini_anche_dal_catalogo_del_nuovo_launcher()
    {
        var file = Path.Combine(Path.GetDirectoryName(_file)!, "catalog-cache.json");
        File.WriteAllText(file, """{"items":{"4fe7":{"item":{"id":"4fe7","keyImages":[{"type":"DieselGameBoxTall","url":"https://cdn1.epicgames.com/item/fn/nuova"}]}}}}""");
        Assert.Equal("https://cdn1.epicgames.com/item/fn/nuova", (await new EpicStore(Web(Online), file, _file).GetAsync("fn", "4fe7"))!.CoverUrl);
        Write(Catalog);
        File.WriteAllText(file, """{"items":{}}""");
        Assert.Equal("https://cdn1.epicgames.com/item/fn/alta", (await new EpicStore(Web(Online), file, _file).GetAsync("fn", "4fe7"))!.CoverUrl);
    }

    [Fact]
    public async Task Senza_catalogo_sul_PC_usa_la_locandina_della_scheda() =>
        Assert.Equal("https://cdn2.unrealengine.com/casa.jpg", (await new EpicStore(Web(Online), _file).GetAsync("fn", "4fe7"))!.CoverUrl);

    [Theory]
    [InlineData("""{"altro":"gioco"}""")]
    [InlineData("""{"fn":"../../altro"}""")]
    [InlineData("<html>")]
    public async Task Senza_scheda_restano_le_immagini(string mapping)
    {
        Write(Catalog);
        var data = (await new EpicStore(Web(("/productmapping", mapping)), _file).GetAsync("fn", "4fe7"))!;
        Assert.Null(data.Info);
        Assert.NotNull(data.CoverUrl);
    }

    [Theory]
    [InlineData("non è base64!")]
    [InlineData("e30=")]
    [InlineData("")]
    public async Task Catalogo_rovinato_e_niente_rete_nessun_dato(string content)
    {
        File.WriteAllText(_file, content);
        Assert.Null(await new EpicStore(Web(), _file).GetAsync("fn", "4fe7"));
    }

    private sealed class FakeWeb((string End, string Body)[] pages) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancel)
        {
            var body = pages.FirstOrDefault(p => request.RequestUri!.AbsolutePath.EndsWith(p.End, StringComparison.Ordinal)).Body;
            return Task.FromResult(new HttpResponseMessage(body is null ? HttpStatusCode.NotFound : HttpStatusCode.OK) { Content = new StringContent(body ?? "") });
        }
    }
}
