using System.Net;
using System.Security.Cryptography;
using System.Text;
using SuperExp.Core.Updates;

namespace SuperExp.Core.Tests;

public sealed class UpdatesTests : IDisposable
{
    private const string Package = "superexp-trasmettitore-windows-x64.exe";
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
    private void Publish(string tag) => _web["https://api.github.com/repos/thomasmilici/SuperExp/releases/latest"] = $$"""{"tag_name":"{{tag}}"}""";

    [Theory]
    [InlineData("v0.2.0", "0.1.0", "0.2.0")]
    [InlineData("v0.10.0", "0.9.0", "0.10.0")]
    [InlineData("v0.1.0", "0.1.0-prova.1", "0.1.0")]
    [InlineData("v0.1.0", "0.1.0", null)]
    [InlineData("v0.1.0", "0.2.0", null)]
    [InlineData("altro", "0.1.0", null)]
    public async Task Trova_solo_versioni_piu_nuove(string tag, string current, string? expected)
    {
        Publish(tag);
        Assert.Equal(expected, await Updates(current).CheckAsync());
    }

    [Fact]
    public async Task Senza_versioni_pubblicate_non_c_e_nulla_da_fare() => Assert.Null(await Updates("0.1.0").CheckAsync());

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
