using System.Buffers.Binary;
using System.Net;
using System.Net.Sockets;
using SuperExp.Servizio;

namespace SuperExp.Servizio.Tests;

public sealed class NetworkProbeTests
{
    private static readonly IPAddress Tv = IPAddress.Parse("192.168.1.20");
    private DateTimeOffset _now = DateTimeOffset.UnixEpoch;

    private static byte[] Hello(byte[] ticket) => [.. "superexp?p"u8, .. ticket];

    [Fact]
    public void Il_permesso_vale_una_volta_sola_e_solo_per_chi_lo_ha_chiesto()
    {
        var probe = new NetworkProbe(() => _now);
        var ticket = probe.Grant(Tv.MapToIPv6(), 50);
        Assert.Null(probe.Redeem(Hello(ticket), IPAddress.Parse("192.168.1.21")));
        Assert.Null(probe.Redeem(Hello(new byte[16]), Tv));
        Assert.Null(probe.Redeem(ticket, Tv));
        Assert.Equal(50, probe.Redeem(Hello(ticket), Tv));
        Assert.Null(probe.Redeem(Hello(ticket), Tv));
    }

    [Fact]
    public void Dopo_dieci_secondi_il_permesso_scade()
    {
        var probe = new NetworkProbe(() => _now);
        var ticket = probe.Grant(Tv, 50);
        _now += TimeSpan.FromSeconds(11);
        Assert.Null(probe.Redeem(Hello(ticket), Tv));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(301)]
    public void Velocita_fuori_misura_non_si_accettano(int mbps) =>
        Assert.Throws<ArgumentOutOfRangeException>(() => new NetworkProbe().Grant(Tv, mbps));

    [Fact]
    public async Task Con_il_permesso_arrivano_i_pacchetti_alla_velocita_chiesta()
    {
        var probe = new NetworkProbe();
        using var discovery = new Discovery(4242, "Salotto", 0, probe);
        using var client = new UdpClient(new IPEndPoint(IPAddress.Loopback, 0));
        client.Client.ReceiveBufferSize = 4 << 20;
        await client.SendAsync(Hello(probe.Grant(IPAddress.Loopback, 10)), new IPEndPoint(IPAddress.Loopback, discovery.Port));
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(5));
        int total, seen = 0, last;
        do
        {
            var packet = (await client.ReceiveAsync(timeout.Token)).Buffer;
            Assert.Equal(NetworkProbe.PacketSize, packet.Length);
            (last, total, seen) = (BinaryPrimitives.ReadInt32BigEndian(packet), BinaryPrimitives.ReadInt32BigEndian(packet.AsSpan(4)), seen + 1);
        } while (last < total - 1);
        Assert.Equal(1070, total); // 10 Mbps per 1,2 secondi
        Assert.Equal(total, seen);
    }
}
