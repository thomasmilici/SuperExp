using System.Buffers.Binary;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;

namespace SuperExp.Servizio;

/// <summary>
/// Prova della rete: per poco più di un secondo manda al ricevitore pacchetti come quelli dello streaming, alla velocità che ha chiesto.
/// Il ricevitore conta quelli arrivati. Parte solo con un permesso appena dato a un dispositivo abbinato, e solo verso il suo indirizzo:
/// così nessuno può far mandare pacchetti dal PC a qualcun altro.
/// </summary>
public sealed class NetworkProbe(Func<DateTimeOffset>? clock = null)
{
    public const int MaxMbps = 300;
    /// <summary>Quanto un pacchetto video di Moonlight, intestazioni comprese.</summary>
    public const int PacketSize = 1400;
    /// <summary>Numero del pacchetto, quanti sono in tutto, microsecondi dall'inizio.</summary>
    public const int HeaderSize = 12;
    public static readonly TimeSpan Length = TimeSpan.FromMilliseconds(1200);
    private static readonly TimeSpan Validity = TimeSpan.FromSeconds(10);
    private const int TicketSize = 16;

    private static ReadOnlySpan<byte> Hello => "superexp?p"u8;

    private readonly Func<DateTimeOffset> _clock = clock ?? (() => DateTimeOffset.UtcNow);
    private readonly Lock _lock = new();
    private (byte[] Ticket, IPAddress Address, int Mbps, DateTimeOffset At)? _granted;

    /// <summary>Un permesso alla volta, da usare una volta sola.</summary>
    public byte[] Grant(IPAddress address, int mbps)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(mbps, 1);
        ArgumentOutOfRangeException.ThrowIfGreaterThan(mbps, MaxMbps);
        var ticket = RandomNumberGenerator.GetBytes(TicketSize);
        lock (_lock) _granted = (ticket, Plain(address), mbps, _clock());
        return ticket;
    }

    /// <summary>Velocità da usare, oppure null se il messaggio non è un permesso valido per questo indirizzo.</summary>
    public int? Redeem(ReadOnlySpan<byte> message, IPAddress address)
    {
        if (message.Length != Hello.Length + TicketSize || !message.StartsWith(Hello)) return null;
        lock (_lock)
        {
            if (_granted is not { } g || !g.Address.Equals(Plain(address)) || _clock() - g.At > Validity
                || !CryptographicOperations.FixedTimeEquals(message[Hello.Length..], g.Ticket)) return null;
            _granted = null;
            return g.Mbps;
        }
    }

    /// <summary>Tiene occupato un thread: con le attese di sistema, che su Windows durano 15 ms, i pacchetti partirebbero a ondate.</summary>
    public static void Send(Socket socket, EndPoint to, int mbps)
    {
        var total = (int)(mbps * 1_000_000L / 8 / PacketSize * Length.TotalSeconds);
        var packet = new byte[PacketSize];
        RandomNumberGenerator.Fill(packet);
        BinaryPrimitives.WriteInt32BigEndian(packet.AsSpan(4), total);
        var watch = Stopwatch.StartNew();
        for (var i = 0; i < total; i++)
        {
            var due = Length * ((double)i / total);
            while (watch.Elapsed < due) Thread.SpinWait(50);
            BinaryPrimitives.WriteInt32BigEndian(packet, i);
            BinaryPrimitives.WriteUInt32BigEndian(packet.AsSpan(8), (uint)watch.Elapsed.TotalMicroseconds);
            try { socket.SendTo(packet, to); }
            catch (SocketException) { } // vale come un pacchetto perso
            catch (ObjectDisposedException) { return; }
        }
    }

    private static IPAddress Plain(IPAddress address) => address.IsIPv4MappedToIPv6 ? address.MapToIPv4() : address;
}
