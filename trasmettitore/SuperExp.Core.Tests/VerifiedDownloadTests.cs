using System.Net;
using System.Security.Cryptography;
using System.Text;
using SuperExp.Core.Updates;

namespace SuperExp.Core.Tests;

public sealed class VerifiedDownloadTests : IDisposable
{
    private static readonly Uri Address = new("https://example.com/programma.exe");
    private readonly string _folder = Directory.CreateTempSubdirectory().FullName;
    public void Dispose() => Directory.Delete(_folder, true);

    private sealed class Fake(string? content) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancel) => Task.FromResult(
            content is null ? new HttpResponseMessage(HttpStatusCode.NotFound) : new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(content) });
    }

    private Task<FileStream?> Download(string? content, string expected) =>
        VerifiedDownload.OpenAsync(new HttpClient(new Fake(content)), Address, Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(expected))), Path.Combine(_folder, "programma.exe"));

    [Fact]
    public async Task Consegna_il_file_se_l_impronta_e_giusta()
    {
        await using var file = await Download("giusto", "giusto");
        Assert.Equal("giusto", File.ReadAllText(file!.Name));
    }

    [Fact]
    public async Task Tra_il_controllo_e_l_avvio_nessuno_puo_cambiarlo()
    {
        if (!OperatingSystem.IsWindows()) return; // solo Windows impedisce davvero la scrittura
        await using var file = await Download("giusto", "giusto");
        Assert.ThrowsAny<IOException>(() => File.WriteAllText(file!.Name, "cambiato"));
        Assert.ThrowsAny<IOException>(() => File.Delete(file!.Name));
    }

    [Theory]
    [InlineData("alterato")]
    [InlineData(null)]
    public async Task Di_un_file_sbagliato_non_resta_nulla(string? content)
    {
        Assert.Null(await Download(content, "giusto"));
        Assert.Empty(Directory.GetFiles(_folder));
    }
}
