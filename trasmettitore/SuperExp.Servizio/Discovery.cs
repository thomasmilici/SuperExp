using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;

namespace SuperExp.Servizio;

/// <summary>
/// Risponde ai ricevitori che cercano il PC sulla rete di casa. Dice solo dove collegarsi:
/// l'identità del PC si verifica con l'abbinamento, non qui.
/// </summary>
public sealed class Discovery : IDisposable
{
    public const int DefaultPort = 47810;
    private static readonly byte[] Question = Encoding.UTF8.GetBytes("superexp?1");

    private readonly UdpClient _socket;
    private readonly byte[] _answer;

    public int Port => ((IPEndPoint)_socket.Client.LocalEndPoint!).Port;

    public Discovery(int servicePort, string name, int port = DefaultPort)
    {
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
                if (question.Buffer.AsSpan().SequenceEqual(Question) && HomeNetwork.Contains(question.RemoteEndPoint.Address))
                    await _socket.SendAsync(_answer, question.RemoteEndPoint);
            }
            catch (ObjectDisposedException) { return; }
            catch (SocketException) when (_socket.Client is null) { return; }
            catch (SocketException) { } // su Windows un destinatario sparito si presenta come errore di lettura
        }
    }
}
