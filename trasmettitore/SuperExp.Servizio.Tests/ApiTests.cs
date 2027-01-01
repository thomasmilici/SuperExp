using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Security.Cryptography;
using System.Text.Json;
using SuperExp.Core.Apollo;
using SuperExp.Core.Steam;
using SuperExp.Core.Stores;
using SuperExp.Servizio;

namespace SuperExp.Servizio.Tests;

/// <summary>Prove con il servizio vero, in HTTPS, sull'indirizzo locale.</summary>
public sealed class ApiTests : IAsyncLifetime
{
    private readonly string _root = Directory.CreateTempSubdirectory("superexp").FullName;
    private Host _host = null!;
    private HttpClient _web = null!;
    private byte[]? _seen;

    public async Task InitializeAsync()
    {
        _host = await Host.StartAsync(new HostOptions(_root, Port: 0, IPAddress.Loopback));
        var handler = new HttpClientHandler
        {
            ServerCertificateCustomValidationCallback = (_, cert, _, _) => { _seen = SHA256.HashData(cert!.RawData); return true; },
        };
        _web = new HttpClient(handler) { BaseAddress = _host.Address };
    }

    public async Task DisposeAsync()
    {
        _web.Dispose();
        await _host.DisposeAsync();
        Directory.Delete(_root, true);
    }

    private void SignIn() => _web.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", _host.Devices.Add("TV"));

    private string Image(string content)
    {
        var file = Path.Combine(_root, "library_capsule.jpg");
        File.WriteAllText(file, content);
        return file;
    }

    private void Library(string? cover = null) => _host.Catalog.Replace([
        new CatalogEntry("steam:620", "Portal 2", DateTimeOffset.UnixEpoch, new GameArtwork(cover, null, null), new GameInfo(null, ["Valve"], [], [], null, 95)),
    ]);

    private async Task<JsonElement> Sync(string? revision = null)
    {
        var reply = await _web.PostAsJsonAsync("/v1/library/sync", new { revision });
        reply.EnsureSuccessStatusCode();
        return await reply.Content.ReadFromJsonAsync<JsonElement>();
    }

    [Fact]
    public async Task Senza_token_si_vede_solo_che_e_SuperExp()
    {
        var health = await _web.GetFromJsonAsync<JsonElement>("/v1/health");
        Assert.Equal("superexp", health.GetProperty("app").GetString());
        Assert.Equal(1, health.GetProperty("protocol").GetInt32());
        Assert.Equal(Environment.MachineName, health.GetProperty("name").GetString());
        Assert.Equal(HttpStatusCode.Unauthorized, (await _web.PostAsJsonAsync("/v1/library/sync", new { })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _web.GetAsync("/v1/artwork/" + new string('0', 64))).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _web.GetAsync("/v1/inesistente")).StatusCode);
    }

    [Fact]
    public async Task L_abbinamento_completo_porta_alla_libreria()
    {
        _host.Pairing.Open();
        var nonce = RandomNumberGenerator.GetBytes(32);
        var start = await (await _web.PostAsJsonAsync("/v1/pair/start", new { name = "TV", commitment = SHA256.HashData(nonce) })).Content.ReadFromJsonAsync<JsonElement>();
        var id = start.GetProperty("id").GetString();
        (await _web.PostAsJsonAsync("/v1/pair/reveal", new { id, nonce })).EnsureSuccessStatusCode();
        Assert.Equal(_host.Pairing.Pending!.Code, Pairing.Code(_seen!, nonce, start.GetProperty("nonce").GetBytesFromBase64()));

        Assert.Equal(HttpStatusCode.Accepted, (await _web.PostAsJsonAsync("/v1/pair/collect", new { id })).StatusCode);
        _host.Pairing.Confirm(id!);
        var token = (await (await _web.PostAsJsonAsync("/v1/pair/collect", new { id })).Content.ReadFromJsonAsync<JsonElement>()).GetProperty("token").GetString();
        _web.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", token);
        Library();
        Assert.Equal(1, (await Sync()).GetProperty("games").GetArrayLength());
    }

    [Fact]
    public async Task La_libreria_contiene_schede_e_locandine_ma_mai_percorsi()
    {
        SignIn();
        Library(Image("locandina"));
        var reply = await Sync();
        var game = reply.GetProperty("games")[0];
        Assert.Equal("steam:620", game.GetProperty("id").GetString());
        Assert.Equal(95, game.GetProperty("info").GetProperty("metacritic").GetInt32());
        Assert.DoesNotContain("library_capsule", reply.GetRawText());

        var image = await _web.GetAsync("/v1/artwork/" + game.GetProperty("cover").GetString());
        Assert.Equal("locandina", await image.Content.ReadAsStringAsync());
        Assert.Equal("image/jpeg", image.Content.Headers.ContentType!.MediaType);
    }

    [Fact]
    public async Task Se_nulla_e_cambiato_la_libreria_non_viene_rimandata()
    {
        SignIn();
        Library();
        var revision = (await Sync()).GetProperty("revision").GetString();
        Library();
        Assert.Equal(JsonValueKind.Null, (await Sync(revision)).GetProperty("games").ValueKind);
        Library(Image("nuova"));
        Assert.Equal(1, (await Sync(revision)).GetProperty("games").GetArrayLength());
    }

    [Fact]
    public async Task Avvia_solo_un_gioco_del_catalogo()
    {
        SignIn();
        Library();
        Assert.Equal(HttpStatusCode.NotFound, (await _web.PostAsJsonAsync("/v1/launch", new { id = "steam:1" })).StatusCode);
        Assert.Null(_host.Launches.Take());
        (await _web.PostAsJsonAsync("/v1/launch", new { id = "steam:620" })).EnsureSuccessStatusCode();
        Assert.Equal(new Reservation("steam:620", null), _host.Launches.Take());
        _host.Launches.Running = "steam:620";
        Assert.Equal("steam:620", (await _web.GetFromJsonAsync<JsonElement>("/v1/status")).GetProperty("running").GetString());
    }

    [Fact]
    public async Task Chiude_solo_il_gioco_aperto()
    {
        var closed = new List<string>();
        _host.CloseRequested += closed.Add;
        Assert.Equal(HttpStatusCode.Unauthorized, (await _web.PostAsJsonAsync("/v1/close", new { id = "steam:620" })).StatusCode);
        SignIn();
        Library();
        // Se intanto si è chiuso da solo va bene così.
        Assert.Equal(HttpStatusCode.NoContent, (await _web.PostAsJsonAsync("/v1/close", new { id = "steam:620" })).StatusCode);
        Assert.Empty(closed);
        _host.Launches.Running = "steam:620";
        Assert.Equal(HttpStatusCode.Conflict, (await _web.PostAsJsonAsync("/v1/close", new { id = "steam:1" })).StatusCode);
        Assert.Empty(closed);
        Assert.Equal(HttpStatusCode.NoContent, (await _web.PostAsJsonAsync("/v1/close", new { id = "steam:620" })).StatusCode);
        Assert.Equal(["steam:620"], closed);
    }

    [Fact]
    public async Task Elenca_i_launcher_e_ne_apre_uno()
    {
        _host.Catalog.Launchers = [new LauncherCard("launcher:epic", "Epic Games", false)];
        Assert.Equal(HttpStatusCode.Unauthorized, (await _web.GetAsync("/v1/launchers")).StatusCode);
        SignIn();
        var launcher = Assert.Single((await _web.GetFromJsonAsync<JsonElement>("/v1/launchers")).GetProperty("launchers").EnumerateArray());
        Assert.Equal(("launcher:epic", "Epic Games", false), (launcher.GetProperty("id").GetString(), launcher.GetProperty("name").GetString(), launcher.GetProperty("usesPad").GetBoolean()));
        (await _web.PostAsJsonAsync("/v1/launch", new { id = "launcher:epic" })).EnsureSuccessStatusCode();
        Assert.Equal(new Reservation("launcher:epic", null), _host.Launches.Take());
    }

    [Fact]
    public async Task Disinstalla_solo_i_giochi_che_sa_togliere_e_mai_quello_aperto()
    {
        var removed = new List<string>();
        _host.UninstallRequested += removed.Add;
        async Task<HttpStatusCode> Ask(string id) => (await _web.PostAsJsonAsync("/v1/uninstall", new { id })).StatusCode;
        Assert.Equal(HttpStatusCode.Unauthorized, await Ask("xbox:gioco"));
        SignIn();
        _host.Catalog.Replace([
            new CatalogEntry("xbox:gioco", "Forza", null, new GameArtwork(null, null, null), null, "launcher:xbox", Removable: true),
            new CatalogEntry("steam:620", "Portal 2", null, new GameArtwork(null, null, null), null, "launcher:steam"),
        ]);
        var games = (await Sync()).GetProperty("games");
        Assert.Equal(("launcher:xbox", true), (games[0].GetProperty("launcher").GetString(), games[0].GetProperty("removable").GetBoolean()));
        Assert.Equal(HttpStatusCode.NotFound, await Ask("steam:620"));
        Assert.Equal(HttpStatusCode.NotFound, await Ask("xbox:altro"));
        _host.Launches.Running = "xbox:gioco";
        Assert.Equal(HttpStatusCode.Conflict, await Ask("xbox:gioco"));
        Assert.Empty(removed);
        _host.Launches.Running = null;
        Assert.Equal(HttpStatusCode.NoContent, await Ask("xbox:gioco"));
        Assert.Equal(["xbox:gioco"], removed);
    }

    [Fact]
    public async Task Il_catalogo_si_manda_solo_se_e_cambiato_e_senza_indirizzi()
    {
        async Task<JsonElement> Ask(string? revision) =>
            await (await _web.PostAsJsonAsync("/v1/store/sync", new { revision })).EnsureSuccessStatusCode().Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(HttpStatusCode.Unauthorized, (await _web.PostAsJsonAsync("/v1/store/sync", new { })).StatusCode);
        SignIn();
        StoreGame game = new("negozio:xbox:9A", "Lupo Bianco", "launcher:xbox", "xbox:lupo", "https://esempio.example/lupo", 7_000_000_000, "Una frase.");
        _host.Catalog.ReplaceStore([game]);
        var reply = await Ask(null);
        Assert.DoesNotContain("esempio.example", reply.GetRawText());
        var card = Assert.Single(reply.GetProperty("games").EnumerateArray());
        Assert.Equal(("negozio:xbox:9A", "launcher:xbox", "xbox:lupo", 7_000_000_000), (card.GetProperty("id").GetString(),
            card.GetProperty("launcher").GetString(), card.GetProperty("game").GetString(), card.GetProperty("size").GetInt64()));
        _host.Catalog.ReplaceStore([game]);
        Assert.Equal(JsonValueKind.Null, (await Ask(reply.GetProperty("revision").GetString())).GetProperty("games").ValueKind);
    }

    [Fact]
    public async Task Le_locandine_del_catalogo_si_cercano_solo_quando_servono()
    {
        var asked = new List<string>();
        _host.StoreArtwork = (game, _) => { asked.Add(game.Id); return Task.FromResult(game.Id == "negozio:xbox:9A" ? Image("lupo") : null); };
        _host.Catalog.ReplaceStore([new("negozio:xbox:9A", "Lupo Bianco", "launcher:xbox", null), new("negozio:xbox:9B", "Senza", "launcher:xbox", null)]);
        var covers = _host.Catalog.Store.Games.Select(g => g.Cover).ToList();
        Assert.Equal(HttpStatusCode.Unauthorized, (await _web.GetAsync("/v1/store/artwork/" + covers[0])).StatusCode);
        SignIn();
        Assert.Equal("lupo", await _web.GetStringAsync("/v1/store/artwork/" + covers[0]));
        Assert.Equal(HttpStatusCode.NotFound, (await _web.GetAsync("/v1/store/artwork/" + covers[1])).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await _web.GetAsync("/v1/store/artwork/altro")).StatusCode);
        Assert.Equal(["negozio:xbox:9A", "negozio:xbox:9B"], asked);
    }

    [Fact]
    public async Task Sospende_il_PC_solo_per_un_dispositivo_abbinato()
    {
        var asked = 0;
        _host.SleepRequested += () => asked++;
        Assert.Equal(HttpStatusCode.Unauthorized, (await _web.PostAsync("/v1/sleep", null)).StatusCode);
        Assert.Equal(0, asked);
        SignIn();
        Assert.Equal(HttpStatusCode.NoContent, (await _web.PostAsync("/v1/sleep", null)).StatusCode);
        Assert.Equal(1, asked);
    }

    [Theory]
    [InlineData(PinOutcome.Accepted, HttpStatusCode.NoContent)]
    [InlineData(PinOutcome.NotAskedYet, HttpStatusCode.Accepted)]
    [InlineData(PinOutcome.NeedsPassword, HttpStatusCode.Conflict)]
    [InlineData(PinOutcome.Unavailable, HttpStatusCode.Conflict)]
    public async Task Il_codice_di_Moonlight_arriva_ad_Apollo_con_il_nome_del_dispositivo(PinOutcome outcome, HttpStatusCode expected)
    {
        (string, string)? seen = null;
        _host.PinRequested = (pin, device, _) => { seen = (pin, device); return Task.FromResult(outcome); };
        Assert.Equal(HttpStatusCode.Unauthorized, (await _web.PostAsJsonAsync("/v1/stream/pair", new { pin = "0482" })).StatusCode);
        Assert.Null(seen);
        SignIn();
        Assert.Equal(expected, (await _web.PostAsJsonAsync("/v1/stream/pair", new { pin = "0482" })).StatusCode);
        Assert.Equal(("0482", "TV"), seen);
    }

    [Theory]
    [InlineData("")]
    [InlineData("48")]
    [InlineData("12345")]
    [InlineData("12a4")]
    [InlineData("١٢٣٤")]
    public async Task Ad_Apollo_arrivano_solo_codici_di_quattro_cifre(string pin)
    {
        _host.PinRequested = (_, _, _) => throw new InvalidOperationException("non doveva arrivare");
        SignIn();
        Assert.Equal(HttpStatusCode.BadRequest, (await _web.PostAsJsonAsync("/v1/stream/pair", new { pin })).StatusCode);
    }

    [Theory]
    [InlineData("0000000000000000000000000000000000000000000000000000000000000000")]
    [InlineData("..%2f..%2fdispositivi.json")]
    public async Task Si_scaricano_solo_le_immagini_del_catalogo(string hash)
    {
        SignIn();
        Library(Image("locandina"));
        Assert.Equal(HttpStatusCode.NotFound, (await _web.GetAsync("/v1/artwork/" + hash)).StatusCode);
    }

    [Fact]
    public async Task Il_certificato_resta_lo_stesso_dopo_il_riavvio()
    {
        await _web.GetAsync("/v1/health");
        await using var second = await Host.StartAsync(new HostOptions(_root, Port: 0, IPAddress.Loopback));
        Assert.Equal(_seen, second.Fingerprint);
    }

    [Theory]
    [InlineData("192.168.1.20", true)]
    [InlineData("10.0.0.5", true)]
    [InlineData("172.16.0.1", true)]
    [InlineData("172.32.0.1", false)]
    [InlineData("127.0.0.1", true)]
    [InlineData("::ffff:192.168.1.20", true)]
    [InlineData("fe80::1", true)]
    [InlineData("fd00::1", true)]
    [InlineData("8.8.8.8", false)]
    [InlineData("2001:4860:4860::8888", false)]
    public void Si_risponde_solo_alla_rete_di_casa(string address, bool allowed) =>
        Assert.Equal(allowed, HomeNetwork.Contains(IPAddress.Parse(address)));

    private sealed class Tuner(TuningResult result) : IStreamTuner
    {
        public StreamTuning? Asked;
        public bool IsPrepared => result != TuningResult.NotPrepared;
        public Task<TuningResult> ApplyAsync(StreamTuning tuning) { Asked = tuning; return Task.FromResult(result); }
    }

    [Fact]
    public async Task Le_regolazioni_arrivano_al_PC()
    {
        SignIn();
        var tuner = new Tuner(TuningResult.Applied);
        _host.Tuner = tuner;
        Assert.True((await _web.GetFromJsonAsync<JsonElement>("/v1/stream/tuning")).GetProperty("prepared").GetBoolean());
        var reply = await _web.PostAsJsonAsync("/v1/stream/tuning", new { lossProtection = 35, maxMbps = 40, encoder = "balanced" });
        Assert.Equal(HttpStatusCode.NoContent, reply.StatusCode);
        Assert.Equal(new StreamTuning(35, 40, EncoderEffort.Balanced), tuner.Asked);
    }

    [Theory]
    [InlineData("""{"encoder":"nvenc_preset = 7"}""")]
    [InlineData("""{"lossProtection":400}""")]
    [InlineData("""{"maxMbps":-1}""")]
    public async Task Una_regolazione_che_non_esiste_non_arriva_ad_Apollo(string body)
    {
        SignIn();
        var tuner = new Tuner(TuningResult.Applied);
        _host.Tuner = tuner;
        var reply = await _web.PostAsync("/v1/stream/tuning", new StringContent(body, System.Text.Encoding.UTF8, "application/json"));
        Assert.Equal(HttpStatusCode.BadRequest, reply.StatusCode);
        Assert.Null(tuner.Asked);
    }

    [Theory]
    [InlineData(TuningResult.Busy, "pc_in_use")]
    [InlineData(TuningResult.NotPrepared, "not_prepared")]
    [InlineData(TuningResult.Failed, "tuning_failed")]
    public async Task Se_le_regolazioni_non_si_applicano_si_dice_perche(TuningResult result, string code)
    {
        SignIn();
        _host.Tuner = new Tuner(result);
        var reply = await _web.PostAsJsonAsync("/v1/stream/tuning", new { });
        Assert.False(reply.IsSuccessStatusCode);
        Assert.Equal(code, (await reply.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("code").GetString());
    }

    [Fact]
    public async Task La_prova_della_rete_si_chiede_con_il_token()
    {
        Assert.Equal(HttpStatusCode.Unauthorized, (await _web.PostAsJsonAsync("/v1/network/probe", new { mbps = 50 })).StatusCode);
        SignIn();
        var reply = await (await _web.PostAsJsonAsync("/v1/network/probe", new { mbps = 50 })).Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal(50, _host.Probe.Redeem([.. "superexp?p"u8, .. reply.GetProperty("ticket").GetBytesFromBase64()], IPAddress.Loopback));
        Assert.Equal(HttpStatusCode.BadRequest, (await _web.PostAsJsonAsync("/v1/network/probe", new { mbps = 5000 })).StatusCode);
    }
}
