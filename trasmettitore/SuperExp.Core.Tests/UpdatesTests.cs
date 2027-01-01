using System.Net;
using System.Security.Cryptography;
using System.Text;
using SuperExp.Core.Updates;

namespace SuperExp.Core.Tests;

public sealed class UpdatesTests : IDisposable
{
    private const string Package = "superexp-trasmettitore-windows-x64.exe";
    private const string Releases = "https://api.github.com/repos/thomasmilici/SuperExp/releases?per_page=30";
    private readonly string _folder = Directory.CreateTempSubdirectory().FullName;
    private readonly Dictionary<string, string> _web = [];

    public void Dispose() => Directory.Delete(_folder, true);

    private sealed class Fake(Dictionary<string, string> pages) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancel) =>
            Task.FromResult(pages.TryGetValue(request.RequestUri!.ToString(), out var text)
                ? new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(text) }
                : new HttpResponseMessage(HttpStatusCode.NotFound));
    }

    private Updates.Updates Updates(string current) => new(new HttpClient(new Fake(_web)), current);
    private void Publish(params string[] tags) => _web[Releases] =
        $"[{string.Join(',', tags.Select(t => $$"""{"tag_name":"{{t}}","assets":[{"name":"{{Package}}"}]}"""))}]";

    [Theory]
    [InlineData("v0.2.0", "0.1.0", "0.2.0")]
    [InlineData("v0.10.0", "0.9.0", "0.10.0")]
    [InlineData("v0.1.0", "0.1.0-prova.1", "0.1.0")]
    [InlineData("v0.1.0", "0.1.0", null)]
    [InlineData("v0.1.0", "0.2.0", null)]
    [InlineData("altro", "0.1.0", null)]
    [InlineData("v0.1.0-prova.5", "0.1.0-prova.4", "0.1.0-prova.5")]
    [InlineData("v0.1.0-prova.10", "0.1.0-prova.9", "0.1.0-prova.10")]
    [InlineData("v0.1.0-prova.3.1", "0.1.0-prova.3", "0.1.0-prova.3.1")]
    [InlineData("v0.1.0-prova.4", "0.1.0-prova.4", null)]
    [InlineData("v0.1.0-prova.3", "0.1.0-prova.4", null)]
    public async Task Trova_solo_versioni_piu_nuove(string tag, string current, string? expected)
    {
        Publish(tag);
        Assert.Equal(expected, await Updates(current).CheckAsync(Package));
    }

    [Fact]
    public async Task Chi_usa_una_versione_definitiva_non_riceve_le_prove()
    {
        Publish("v0.3.0-prova.1", "v0.2.0");
        Assert.Equal("0.2.0", await Updates("0.1.0").CheckAsync(Package));
        Assert.Equal("0.3.0-prova.1", await Updates("0.1.0-prova.4").CheckAsync(Package));
    }

    [Fact]
    public async Task Sceglie_la_piu_nuova_in_qualunque_ordine()
    {
        Publish("v0.1.0-prova.5", "v0.1.0-prova.7", "v0.1.0-prova.6");
        Assert.Equal("0.1.0-prova.7", await Updates("0.1.0-prova.4").CheckAsync(Package));
    }

    [Fact]
    public async Task Una_versione_senza_il_proprio_pacchetto_non_si_propone()
    {
        Publish("v0.2.0");
        Assert.Null(await Updates("0.1.0").CheckAsync("altro.exe"));
    }

    [Fact]
    public async Task Senza_versioni_pubblicate_non_c_e_nulla_da_fare() => Assert.Null(await Updates("0.1.0").CheckAsync(Package));

    [Theory]
    [InlineData("0.1.0-prova.5", "0.2.0-prova.1")] // anche se questa copia è già aggiornata, o lo è di più
    [InlineData("0.9.0-prova.1", "0.2.0-prova.1")]
    [InlineData("0.1.0", "0.1.0")]
    public async Task Per_un_dispositivo_nuovo_da_il_download_della_versione_piu_recente(string current, string expected)
    {
        Publish("v0.1.0-prova.5", "v0.2.0-prova.1", "v0.1.0");
        Assert.Equal($"https://github.com/thomasmilici/SuperExp/releases/download/v{expected}/{Package}", (await Updates(current).LatestAsync(Package))?.ToString());
    }

    [Fact]
    public async Task Il_download_salta_le_versioni_senza_quel_pacchetto()
    {
        _web[Releases] = """[{"tag_name":"v0.3.0","assets":[{"name":"altro.exe"}]},{"tag_name":"v0.2.0","assets":[{"name":"app.apk"}]}]""";
        Assert.EndsWith("/v0.2.0/app.apk", (await Updates("0.3.0").LatestAsync("app.apk"))!.ToString());
        Assert.Null(await Updates("0.3.0").LatestAsync("manca.apk"));
    }

    [Fact]
    public async Task Senza_rete_non_c_e_un_download() => Assert.Null(await Updates("0.1.0").LatestAsync(Package));

    [Fact]
    public async Task Scarica_il_pacchetto_se_l_impronta_e_giusta()
    {
        Release("contenuto", Hash("contenuto"));
        var file = await Updates("0.1.0").DownloadAsync("0.2.0", Package, _folder);
        Assert.Equal("contenuto", File.ReadAllText(file!));
    }

    [Fact]
    public async Task Butta_un_pacchetto_alterato()
    {
        Release("alterato", Hash("contenuto"));
        Assert.Null(await Updates("0.1.0").DownloadAsync("0.2.0", Package, _folder));
        Assert.Empty(Directory.GetFiles(_folder));
    }

    private void Release(string content, string hash)
    {
        const string root = "https://github.com/thomasmilici/SuperExp/releases/download/v0.2.0/";
        _web[root + Package] = content;
        _web[root + "SHA256SUMS"] = $"{Hash("altro")}  altro.exe\n{hash}  {Package}\n";
    }

    private static string Hash(string text) => Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(text)));
}
