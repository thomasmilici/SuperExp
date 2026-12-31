using System.IO.Pipes;

namespace SuperExp.Servizio;

/// <summary>
/// Apollo segue il ponte: finché vive, la sessione è aperta. Il lavoro lo fa SuperExp, che è già attivo:
/// tra i due c'è un canale locale riservato allo stesso utente. Una partita alla volta.
/// </summary>
public sealed class BridgeServer : IAsyncDisposable
{
    private readonly CancellationTokenSource _stop = new();
    private readonly Task _loop;

    /// <param name="play">Conduce la partita e ne restituisce l'esito. Si annulla se Apollo chiude il ponte.</param>
    public BridgeServer(string name, Func<CancellationToken, Task<int>> play) => _loop = ListenAsync(name, play);

    public async ValueTask DisposeAsync()
    {
        await _stop.CancelAsync();
        try { await _loop; } catch (OperationCanceledException) { }
        _stop.Dispose();
    }

    private async Task ListenAsync(string name, Func<CancellationToken, Task<int>> play)
    {
        while (true)
        {
            await using var pipe = new NamedPipeServerStream(name, PipeDirection.InOut, 1, PipeTransmissionMode.Byte, PipeOptions.Asynchronous | PipeOptions.CurrentUserOnly);
            try
            {
                await pipe.WaitForConnectionAsync(_stop.Token);
                await ServeAsync(pipe, play);
            }
            catch (IOException) { } // ponte sparito: si aspetta il prossimo
        }
    }

    private async Task ServeAsync(NamedPipeServerStream pipe, Func<CancellationToken, Task<int>> play)
    {
        using var gone = CancellationTokenSource.CreateLinkedTokenSource(_stop.Token);
        var watching = WatchAsync(pipe, gone);
        byte outcome;
        try { outcome = (byte)await play(gone.Token); }
        catch (OperationCanceledException) when (!_stop.IsCancellationRequested) { return; }
        catch (Exception e) when (e is not OperationCanceledException) { outcome = 1; }
        await pipe.WriteAsync(new[] { outcome }, _stop.Token);
        await pipe.FlushAsync(_stop.Token);
        await watching; // il ponte chiude dopo aver letto l'esito
    }

    // Il ponte non scrive mai: la lettura termina solo quando si chiude.
    private static async Task WatchAsync(NamedPipeServerStream pipe, CancellationTokenSource gone)
    {
        try { while (await pipe.ReadAsync(new byte[1], gone.Token) > 0) { } }
        catch (Exception e) when (e is IOException or OperationCanceledException) { }
        try { await gone.CancelAsync(); } catch (ObjectDisposedException) { }
    }
}

public static class BridgeClient
{
    /// <summary>Sotto i 5 secondi Apollo crede che il gioco si sia staccato e tiene aperta la sessione sul desktop.</summary>
    public static readonly TimeSpan MinimumLife = TimeSpan.FromSeconds(7);

    public static async Task<int> RunAsync(string name, TimeSpan connectWithin, TimeSpan minimumLife, CancellationToken cancel = default)
    {
        var life = Task.Delay(minimumLife, cancel);
        var outcome = await AskAsync(name, connectWithin, cancel);
        await life;
        return outcome;
    }

    private static async Task<int> AskAsync(string name, TimeSpan connectWithin, CancellationToken cancel)
    {
        try
        {
            await using var pipe = new NamedPipeClientStream(".", name, PipeDirection.InOut, PipeOptions.Asynchronous | PipeOptions.CurrentUserOnly);
            await pipe.ConnectAsync(connectWithin, cancel);
            var reply = new byte[1];
            return await pipe.ReadAsync(reply, cancel) == 1 ? reply[0] : 1;
        }
        catch (Exception e) when (e is IOException or TimeoutException or UnauthorizedAccessException) { return 1; }
    }
}
