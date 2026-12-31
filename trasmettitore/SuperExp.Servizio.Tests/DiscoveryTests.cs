using System.Net;
using System.Net.Sockets;
using System.Text;
using SuperExp.Servizio;

namespace SuperExp.Servizio.Tests;

public sealed class DiscoveryTests
{
    private static async Task<string?> Ask(string text)
    {
        using var discovery = new Discovery(4242, "Salotto", 0);
        using var client = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        await client.SendAsync(Encoding.UTF8.GetBytes(text), new IPEndPoint(IPAddress.Loopback, discovery.Port));
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(1));
        try { return Encoding.UTF8.GetString((await client.ReceiveAsync(timeout.Token)).Buffer); }
        catch (OperationCanceledException) { return null; }
    }

    [Fact]
    public async Task Risponde_a_chi_cerca_SuperExp() =>
        Assert.Equal("""{"app":"superexp","port":4242,"name":"Salotto"}""", await Ask("superexp?1"));

    [Fact]
    public async Task Ignora_ogni_altra_richiesta() => Assert.Null(await Ask("altro"));
}
