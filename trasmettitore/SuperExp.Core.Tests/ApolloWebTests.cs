using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using SuperExp.Core.Apollo;

namespace SuperExp.Core.Tests;

public sealed class ApolloWebTests
{
    /// <summary>Risponde come la pagina web di Apollo 0.4.6: una password sola, e un biscotto per chi è entrato.</summary>
    private sealed class FakeApollo : HttpMessageHandler
    {
        public string? Name, Password, Cookie;
        public bool Off, MoonlightWaiting;
        public (string Pin, string Device)? Paired;
        public bool MoonlightGivesUp;
        /// <summary>Dispositivi abbinati: nome, permessi e altre scelte che non vanno perse.</summary>
        public readonly Dictionary<string, JsonObject> Clients = [];

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancel)
        {
            if (Off) throw new HttpRequestException("spento");
            if (request.Method == HttpMethod.Post) Assert.Equal("application/json", request.Content!.Headers.ContentType!.MediaType);
            var body = JsonDocument.Parse(request.Content is { } sent ? await sent.ReadAsStringAsync(cancel) : "{}").RootElement;
            string Text(string name) => body.TryGetProperty(name, out var v) ? v.GetString()! : "";
            var inside = Cookie is not null && request.Headers.TryGetValues("Cookie", out var c) && c.Single() == Cookie;
            switch (request.RequestUri!.AbsolutePath)
            {
                case "/api/password":
                    if (Name is not null && !inside) return new(HttpStatusCode.Unauthorized);
                    if (Text("newPassword") != Text("confirmNewPassword")) return new(HttpStatusCode.BadRequest);
                    (Name, Password, Cookie) = (Text("newUsername"), Text("newPassword"), null);
                    return Json(true);
                case "/api/login":
                    if (Name is null || Text("username") != Name || Text("password") != Password) return new(HttpStatusCode.Unauthorized);
                    Cookie = "auth=" + Guid.NewGuid().ToString("N");
                    var reply = new HttpResponseMessage(HttpStatusCode.OK);
                    reply.Headers.Add("Set-Cookie", Cookie + "; Secure; SameSite=Strict; Max-Age=2592000; Path=/");
                    return reply;
                case "/api/pin":
                    if (!inside) return new(HttpStatusCode.Unauthorized);
                    if (!MoonlightWaiting) return Json(false);
                    Paired = (Text("pin"), Text("name"));
                    if (!MoonlightGivesUp) _pending = Text("name");
                    return Json(true);
                case "/api/clients/list":
                    if (!inside) return new(HttpStatusCode.Unauthorized);
                    var list = new JsonObject { ["status"] = true, ["named_certs"] = new JsonArray([.. Clients.Values.Select(c => c.DeepClone())]) };
                    // Il dispositivo compare poco dopo il codice, quando Moonlight ha finito la sua parte.
                    if (_pending is { } name) { Add(name, Clients.Count == 0 ? 0x071F1F00u : 0x03000000u); _pending = null; }
                    return new(HttpStatusCode.OK) { Content = new StringContent(list.ToJsonString()) };
                case "/api/clients/update":
                    if (!inside) return new(HttpStatusCode.Unauthorized);
                    Clients[Text("uuid")] = JsonNode.Parse(body.GetRawText())!.AsObject();
                    return Json(true);
                default: return new(HttpStatusCode.NotFound);
            }
        }

        private string? _pending;
        public void Add(string name, uint permissions)
        {
            var id = Guid.NewGuid().ToString();
            Clients[id] = new JsonObject { ["uuid"] = id, ["name"] = name, ["perm"] = permissions, ["display_mode"] = "1920x1080x60" };
        }

        private static HttpResponseMessage Json(bool status) =>
            new(HttpStatusCode.OK) { Content = new StringContent(status ? """{"status":true}""" : """{"status":false}""") };
    }

    private readonly FakeApollo _apollo = new();
    private ApolloLogin? _saved;
    private ApolloWeb Web() => new(new HttpClient(_apollo) { BaseAddress = new Uri("https://127.0.0.1:47990") }, () => _saved, l => _saved = l);

    [Fact]
    public async Task Su_un_Apollo_nuovo_crea_la_password_e_la_conserva()
    {
        Assert.Equal(ApolloAccess.Ready, await Web().OpenAsync());
        Assert.Equal(_apollo.Password, _saved!.Password);
        Assert.Equal(_apollo.Name, _saved.Name);
        Assert.True(_saved.Password.Length >= 20);
    }

    [Fact]
    public async Task Le_volte_dopo_usa_la_password_conservata()
    {
        await Web().OpenAsync();
        var first = _saved;
        Assert.Equal(ApolloAccess.Ready, await Web().OpenAsync());
        Assert.Equal(first, _saved);
    }

    [Fact]
    public async Task Una_password_scelta_dall_utente_non_si_tocca()
    {
        (_apollo.Name, _apollo.Password) = ("io", "mia");
        Assert.Equal(ApolloAccess.NeedsPassword, await Web().OpenAsync());
        Assert.Null(_saved);
        Assert.Equal("mia", _apollo.Password);
    }

    [Fact]
    public async Task La_password_scritta_dall_utente_si_conserva_solo_se_e_giusta()
    {
        (_apollo.Name, _apollo.Password) = ("io", "mia");
        var web = Web();
        Assert.Equal(ApolloAccess.NeedsPassword, await web.UseAsync(new("io", "sbagliata")));
        Assert.Null(_saved);
        Assert.Equal(ApolloAccess.Ready, await web.UseAsync(new("io", "mia")));
        Assert.Equal(new ApolloLogin("io", "mia"), _saved);
    }

    [Fact]
    public async Task Se_Apollo_e_fermo_non_si_perde_nulla()
    {
        _saved = new("io", "mia");
        _apollo.Off = true;
        Assert.Equal(ApolloAccess.Unavailable, await Web().OpenAsync());
        Assert.Equal(PinOutcome.Unavailable, await Web().SendPinAsync("1234", "TV"));
        Assert.Equal(new ApolloLogin("io", "mia"), _saved);
    }

    [Fact]
    public async Task Il_codice_vale_solo_quando_Moonlight_lo_sta_aspettando()
    {
        var web = Web();
        Assert.Equal(PinOutcome.NotAskedYet, await web.SendPinAsync("1234", "TV"));
        _apollo.MoonlightWaiting = true;
        Assert.Equal(PinOutcome.Accepted, await web.SendPinAsync("1234", "TV"));
        Assert.Equal(("1234", "TV"), _apollo.Paired);
    }

    [Fact]
    public async Task Il_dispositivo_nuovo_puo_avviare_e_comandare_ma_non_toccare_i_file()
    {
        _apollo.Add("Telefono", 0x03000000); // abbinato prima: resta com'è
        _apollo.MoonlightWaiting = true;
        Assert.Equal(PinOutcome.Accepted, await Web().SendPinAsync("1234", "TV"));
        var tv = _apollo.Clients.Values.Single(c => (string?)c["name"] == "TV");
        Assert.Equal(0x07001F00u, (uint)tv["perm"]!);
        Assert.Equal("1920x1080x60", (string?)tv["display_mode"]);
        Assert.Equal(0x03000000u, (uint)_apollo.Clients.Values.Single(c => (string?)c["name"] == "Telefono")["perm"]!);
    }

    [Fact]
    public async Task Se_Moonlight_rinuncia_non_si_dice_che_e_abbinato()
    {
        (_apollo.MoonlightWaiting, _apollo.MoonlightGivesUp) = (true, true);
        var web = Web();
        web.Patience = TimeSpan.Zero;
        Assert.Equal(PinOutcome.NotAskedYet, await web.SendPinAsync("1234", "TV"));
    }

    [Fact]
    public async Task Se_qualcun_altro_entra_in_Apollo_si_rientra_da_soli()
    {
        var web = Web();
        await web.OpenAsync();
        _apollo.Cookie = "auth=altro"; // Apollo tiene una sola sessione alla volta
        _apollo.MoonlightWaiting = true;
        Assert.Equal(PinOutcome.Accepted, await web.SendPinAsync("1234", "TV"));
    }

    [Fact]
    public async Task Senza_la_password_il_codice_non_parte()
    {
        (_apollo.Name, _apollo.Password) = ("io", "mia");
        Assert.Equal(PinOutcome.NeedsPassword, await Web().SendPinAsync("1234", "TV"));
    }
}
