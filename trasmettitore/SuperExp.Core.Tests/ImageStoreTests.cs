using System.Net;

namespace SuperExp.Core.Tests;

public sealed class ImageStoreTests : IDisposable
{
    private const string Good = "https://store-images.s-microsoft.com/image/a?w=1";
    private static readonly byte[] Jpeg = [0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3];
    private readonly string _folder = Directory.CreateTempSubdirectory().FullName;
    private readonly List<string> _asked = [];
    private byte[] _content = Jpeg;
    private readonly ImageStore _store;

    public ImageStoreTests() => _store = new ImageStore(_folder, new HttpClient(new Fake(this)));
    public void Dispose() => Directory.Delete(_folder, true);

    private sealed class Fake(ImageStoreTests test) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancel)
        {
            test._asked.Add(request.RequestUri!.ToString());
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = new ByteArrayContent(test._content) });
        }
    }

    [Fact]
    public async Task Scarica_una_volta_sola()
    {
        Assert.Null(_store.Find(Good));
        Assert.True(await _store.DownloadAsync(Good));
        Assert.False(await _store.DownloadAsync(Good));
        Assert.Equal(Jpeg, File.ReadAllBytes(_store.Find(Good)!));
        Assert.Single(_asked);
    }

    [Theory]
    [InlineData("http://store-images.s-microsoft.com/image/a")]
    [InlineData("https://altrove.example/a.jpg")]
    [InlineData("file:///etc/passwd")]
    [InlineData("rotto")]
    public async Task Scarica_solo_dai_due_negozi(string url)
    {
        Assert.False(await _store.DownloadAsync(url));
        Assert.Empty(_asked);
    }

    [Fact]
    public async Task Quello_che_non_e_un_immagine_si_butta()
    {
        _content = "<html>"u8.ToArray();
        Assert.False(await _store.DownloadAsync(Good));
        Assert.Null(_store.Find(Good));
        Assert.Empty(Directory.GetFiles(_folder));
    }

    [Fact]
    public async Task Toglie_le_immagini_che_non_servono_piu()
    {
        const string other = "https://shared.steamstatic.com/b.jpg";
        await _store.DownloadAsync(Good);
        await _store.DownloadAsync(other);
        _store.KeepOnly([other]);
        Assert.Null(_store.Find(Good));
        Assert.NotNull(_store.Find(other));
    }

    // Intestazione JPEG con le misure, seguita da tanti byte quanti ne servono alla prova.
    private static byte[] Sized(int width, int height, int length)
    {
        byte[] head = [0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 0, 0, 0xFF, 0xC0, 0, 17, 8, (byte)(height >> 8), (byte)height, (byte)(width >> 8), (byte)width];
        return [.. head, .. new byte[length - head.Length]];
    }

    [Theory]
    [InlineData(130_000, true)] // un logo su fondo nero
    [InlineData(400_000, false)]
    public async Task Una_locandina_quasi_vuota_lascia_il_posto_alla_riserva(int length, bool replaced)
    {
        const string spare = "https://shared.steamstatic.com/b.jpg";
        _content = Sized(1200, 1800, length);
        await _store.DownloadAsync(Good);
        Assert.Equal(_store.Find(Good), _store.Best(Good, spare)); // finché la riserva non c'è, meglio questa
        _content = Sized(600, 900, 180_000);
        await _store.DownloadAsync(spare);
        Assert.Equal(_store.Find(replaced ? spare : Good), _store.Best(Good, spare));
    }

    [Fact]
    public async Task Senza_locandina_vale_la_riserva()
    {
        await _store.DownloadAsync(Good);
        Assert.Equal(_store.Find(Good), _store.Best(null, Good));
    }
}
