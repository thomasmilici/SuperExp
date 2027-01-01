using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;

namespace SuperExp.Servizio;

/// <summary>
/// Risponde ai ricevitori che cercano il PC sulla rete di casa. Dice solo dove collegarsi:
/// l'identità del PC si verifica con l'abbinamento, non qui. Dalla stessa porta parte la prova della rete.
/// </summary>
public sealed class Discovery : IDisposable
{
    public const int DefaultPort = 47810;
    private static readonly byte[] Question = Encoding.UTF8.GetBytes("superexp?1");

    private readonly UdpClient _socket;
    private readonly byte[] _answer;
    private readonly NetworkProbe? _probe;

    public int Port => ((IPEndPoint)_socket.Client.LocalEndPoint!).Port;

    public Discovery(int servicePort, string name, int port = DefaultPort, NetworkProbe? probe = null)
    {
        _probe = probe;
        _answer = JsonSerializer.SerializeToUtf8Bytes(new { app = "superexp", port = servicePort, name });
        _socket = new UdpClient(new IPEndPoint(IPAddress.Any, port));
        _ = ListenAsync();
    }

    public void Dispose() => _socket.Dispose();

    private async Task ListenAsync()
    {
        while (true)
        {
            try
            {
                var question = await _socket.ReceiveAsync();
                var from = question.RemoteEndPoint;
                if (!HomeNetwork.Contains(from.Address)) continue;
                if (question.Buffer.AsSpan().SequenceEqual(Question))
                    await _socket.SendAsync(_answer, from);
                else if (_probe?.Redeem(question.Buffer, from.Address) is { } mbps)
                    _ = Task.Factory.StartNew(() => NetworkProbe.Send(_socket.Client, from, mbps), TaskCreationOptions.LongRunning);
            }
            catch (ObjectDisposedException) { return; }
            catch (SocketException) when (_socket.Client is null) { return; }
            catch (SocketException) { } // su Windows un destinatario sparito si presenta come errore di lettura
        }
    }
}
