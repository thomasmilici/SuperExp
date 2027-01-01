using System.Net;
using SuperExp.Core.Launchers;
using SuperExp.Core.Steam;
using SuperExp.Core.Stores;
using SuperExp.Core.Xbox;

namespace SuperExp.Core.Tests;

public sealed class GamePassCatalogTests
{
    private const string Ids = """[{"siglId":"x","title":"Tutti i giochi per PC"},{"id":"9AAAAAAAAAA1"},{"id":"9AAAAAAAAAA2"},{"id":"../../altro"},{}]""";

    private static string Product(string id, string title, string rest = "", string type = "Game") => $$"""
        {"ProductId":"{{id}}","ProductType":"{{type}}","LocalizedProperties":[{"ProductTitle":"{{title}}","ShortDescription":"Una frase.","Images":[{"ImagePurpose":"Poster","Width":1440,"Height":2160,"Uri":"//store-images.s-microsoft.com/image/a"}]}]{{rest}}}
        """;

    private const string Packages = """
        ,"Properties":{"PackageFamilyName":"Nevaio.Lupo_0123456789abc"},"DisplaySkuAvailabilities":[{"Sku":{"Properties":{"Packages":[
          {"MaxDownloadSizeInBytes":90000000000,"PlatformDependencies":[{"PlatformName":"Windows.Xbox"}]},
          {"MaxDownloadSizeInBytes":7503421440,"PlatformDependencies":[{"PlatformName":"Windows.Desktop"}]}]}}}]
        """;

    [Fact]
    public void L_elenco_tiene_solo_i_codici_ben_fatti() => Assert.Equal(["9AAAAAAAAAA1", "9AAAAAAAAAA2"], GamePassCatalog.ParseList(Ids)!);

    [Theory]
    [InlineData("rotto")]
    [InlineData("{}")]
    [InlineData("[]")]
    public void Un_elenco_illeggibile_o_vuoto_non_vale(string json) => Assert.Null(GamePassCatalog.ParseList(json));

    [Fact]
    public void Ogni_gioco_ha_locandina_piccola_misura_per_PC_e_nome_che_avra_da_installato()
    {
        var game = Assert.Single(GamePassCatalog.Parse($$"""{"Products":[{{Product("9AAAAAAAAAA1", "Lupo Bianco", Packages)}}]}""")!);
        Assert.Equal(new StoreGame("negozio:xbox:9AAAAAAAAAA1", "Lupo Bianco", "launcher:xbox", "xbox:Nevaio.Lupo_0123456789abc",
            "https://store-images.s-microsoft.com/image/a?w=480&q=90&format=jpg", 7503421440, "Una frase."), game);
    }

    [Fact]
    public void Una_raccolta_senza_pacchetto_resta_ma_senza_misura()
    {
        var game = Assert.Single(GamePassCatalog.Parse($$"""{"Products":[{{Product("9AAAAAAAAAA1", "Raccolta")}},{{Product("9AAAAAAAAAA2", "Aggiunta", type: "Durable")}}]}""")!);
        Assert.Equal((null, null), (game.Game, game.Size));
    }

    [Fact]
    public async Task Chiede_le_schede_a_gruppi_e_mette_insieme_i_due_elenchi_senza_doppioni()
    {
        var asked = new List<string>();
        var list = "[{}," + string.Join(',', Enumerable.Range(10, 25).Select(i => $$"""{"id":"9AAAAAAAAA{{i}}"}""")) + "]";
        var games = await new GamePassCatalog(Web(address =>
        {
            asked.Add(address);
            if (address.Contains("sigls")) return list;
            var ids = address.Split("bigIds=")[1].Split(',');
            return $$"""{"Products":[{{string.Join(',', ids.Select(i => Product(i, "Gioco " + i)))}}]}""";
        }), TimeSpan.Zero).GetAsync();
        Assert.Equal(25, games!.Count);
        Assert.Equal(2 + 2, asked.Count);
    }

    [Fact]
    public async Task Se_manca_un_gruppo_il_catalogo_non_vale()
    {
        Assert.Null(await new GamePassCatalog(Web(a => a.Contains("sigls") ? Ids : null), TimeSpan.Zero).GetAsync());
    }

    [Fact]
    public async Task Di_una_raccolta_si_guarda_il_gioco_che_contiene()
    {
        const string bundle = ""","DisplaySkuAvailabilities":[{"Sku":{"Properties":{"BundledSkus":[{"BigId":"9BBBBBBBBBB1"},{"BigId":"9BBBBBBBBBB2"},{"BigId":"?"}]}}}]""";
        var games = await new GamePassCatalog(Web(a =>
            a.Contains("sigls") ? """[{},{"id":"9AAAAAAAAAA1"}]"""
            : a.EndsWith("9AAAAAAAAAA1") ? $$"""{"Products":[{{Product("9AAAAAAAAAA1", "Lupo Bianco Standard Edition", bundle)}}]}"""
            : a.EndsWith("9BBBBBBBBBB1,9BBBBBBBBBB2") ? $$"""{"Products":[{{Product("9BBBBBBBBBB1", "Costume", type: "Durable")}},{{Product("9BBBBBBBBBB2", "Lupo Bianco", Packages)}}]}"""
            : null), TimeSpan.Zero).GetAsync();
        var game = Assert.Single(games!);
        Assert.Equal(("negozio:xbox:9AAAAAAAAAA1", "Lupo Bianco Standard Edition", "xbox:Nevaio.Lupo_0123456789abc", 7503421440L), (game.Id, game.Title, game.Game, game.Size!.Value));
    }

    internal static HttpClient Web(Func<string, string?> answer) => new(new Fake(answer));

    private sealed class Fake(Func<string, string?> answer) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancel) =>
            Task.FromResult(answer(request.RequestUri!.OriginalString) is { } text
                ? new HttpResponseMessage { Content = new StringContent(text) } : new HttpResponseMessage(HttpStatusCode.Unauthorized));
    }
}

public sealed class SteamOwnedTests
{
    private const string Key = "0123456789ABCDEF0123456789ABCDEF";

    [Fact]
    public void Legge_i_giochi_posseduti()
    {
        var games = SteamOwned.Parse("""{"response":{"game_count":2,"games":[{"appid":620,"name":"Portal 2"},{"appid":7}]}}""")!;
        Assert.Equal([new StoreGame("negozio:steam:620", "Portal 2", "launcher:steam", "steam:620")], games);
    }

    [Theory]
    [InlineData("""{"response":{}}""")]
    [InlineData("rotto")]
    public void Un_profilo_che_non_si_legge_non_e_un_elenco_vuoto(string json) => Assert.Null(SteamOwned.Parse(json));

    [Fact]
    public async Task Con_una_chiave_sbagliata_non_c_e_elenco() =>
        Assert.Null(await new SteamOwned(GamePassCatalogTests.Web(_ => null)).GetAsync(Key, 76561197960287930));

    [Theory]
    [InlineData(" 0123456789abcdef0123456789ABCDEF ", Key)]
    [InlineData("0123456789ABCDEF&x=1", null)]
    [InlineData("", null)]
    public void La_chiave_si_controlla_prima_di_usarla(string text, string? key) => Assert.Equal(key, SteamOwned.Key(text));

    [Fact]
    public void L_account_e_l_ultimo_entrato()
    {
        const string users = """
            "users"
            {
              "76561197960287930" { "AccountName" "uno" "MostRecent" "0" }
              "76561197960287931" { "AccountName" "due" "MostRecent" "1" }
            }
            """;
        Assert.Equal(76561197960287931ul, SteamOwned.Account(users));
        Assert.Null(SteamOwned.Account("\"users\" { }"));
        Assert.Null(SteamOwned.Account("{ rotto"));
    }
}

public sealed class StoreShelfTests : IDisposable
{
    private readonly string _folder = Directory.CreateTempSubdirectory("superexp").FullName;
    private DateTimeOffset _now = DateTimeOffset.UnixEpoch;
    private int _asked;

    public void Dispose() => Directory.Delete(_folder, true);

    private StoreShelf Shelf() => new(Path.Combine(_folder, "negozi.json"), () => _now);

    private Task<IReadOnlyList<StoreGame>?> Answer(params string[] titles)
    {
        _asked++;
        return Task.FromResult<IReadOnlyList<StoreGame>?>([.. titles.Select(t => new StoreGame("negozio:xbox:" + t, t, "launcher:xbox", null))]);
    }

    [Fact]
    public async Task Un_elenco_vale_un_giorno_e_resta_dopo_un_riavvio()
    {
        Assert.True(await Shelf().RefreshAsync("xbox", _ => Answer("Uno")));
        Assert.Equal("Uno", Assert.Single(Shelf().Games).Title);
        Assert.False(await Shelf().RefreshAsync("xbox", _ => Answer("Due")));
        _now += TimeSpan.FromDays(1);
        Assert.True(await Shelf().RefreshAsync("xbox", _ => Answer("Due")));
        Assert.Equal("Due", Assert.Single(Shelf().Games).Title);
    }

    [Fact]
    public async Task Se_il_negozio_non_risponde_resta_l_elenco_di_prima_e_si_riprova_dopo_un_ora()
    {
        var shelf = Shelf();
        await shelf.RefreshAsync("xbox", _ => Answer("Uno"));
        _now += TimeSpan.FromDays(1);
        Assert.False(await shelf.RefreshAsync("xbox", _ => { _asked++; return Task.FromResult<IReadOnlyList<StoreGame>?>(null); }));
        Assert.Equal("Uno", Assert.Single(shelf.Games).Title);
        Assert.False(await shelf.RefreshAsync("xbox", _ => Answer("Due")));
        Assert.Equal(2, _asked);
        _now += TimeSpan.FromHours(1);
        Assert.True(await shelf.RefreshAsync("xbox", _ => Answer("Due")));
    }

    [Fact]
    public async Task Una_fonte_tolta_porta_via_solo_i_suoi_giochi()
    {
        var shelf = Shelf();
        await shelf.RefreshAsync("xbox", _ => Answer("Uno"));
        await shelf.RefreshAsync("steam", _ => Answer("Due"));
        shelf.Forget("steam");
        Assert.Equal("Uno", Assert.Single(shelf.Games).Title);
        Assert.Equal("Uno", Assert.Single(Shelf().Games).Title);
    }
}

public sealed class StorePageTests
{
    [Theory]
    [InlineData("negozio:steam:620", "steam://install/620")]
    [InlineData("negozio:xbox:9AAAAAAAAAA1", "msxbox://game/?productId=9AAAAAAAAAA1")]
    [InlineData("negozio:epic:x", null)]
    [InlineData("steam:620", "steam://uninstall/620")]
    public void Un_gioco_del_negozio_si_installa_e_uno_della_libreria_si_toglie(string id, string? page) => Assert.Equal(page, LauncherApps.Page(id));
}
