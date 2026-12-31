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
}
