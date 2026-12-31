namespace SuperExp.Servizio.Tests;

public class BridgeTests
{
    private readonly string _name = "superexp-test-" + Guid.NewGuid().ToString("N");
    private static readonly TimeSpan Wait = TimeSpan.FromSeconds(5);

    [Fact]
    public async Task Il_ponte_resta_vivo_finche_la_partita_non_finisce()
    {
        var end = new TaskCompletionSource<int>();
        await using var server = new BridgeServer(_name, _ => end.Task);
        var bridge = BridgeClient.RunAsync(_name, Wait, TimeSpan.Zero);
        await Task.Delay(300);
        Assert.False(bridge.IsCompleted);
        end.SetResult(7);
        Assert.Equal(7, await bridge.WaitAsync(Wait));
    }

    [Fact]
    public async Task Se_il_ponte_viene_chiuso_la_partita_lo_sa()
    {
        var closed = new TaskCompletionSource();
        await using var server = new BridgeServer(_name, async stop =>
        {
            await using var _ = stop.Register(closed.SetResult);
            await closed.Task;
            return 0;
        });
        using var kill = new CancellationTokenSource(300);
        await Assert.ThrowsAnyAsync<OperationCanceledException>(() => BridgeClient.RunAsync(_name, Wait, TimeSpan.Zero, kill.Token));
        await closed.Task.WaitAsync(Wait);
    }

    [Fact]
    public async Task Dopo_una_partita_se_ne_puo_aprire_un_altra()
    {
        var count = 0;
        await using var server = new BridgeServer(_name, _ => Task.FromResult(++count));
        Assert.Equal(1, await BridgeClient.RunAsync(_name, Wait, TimeSpan.Zero));
        Assert.Equal(2, await BridgeClient.RunAsync(_name, Wait, TimeSpan.Zero));
    }

    [Fact]
    public async Task Un_errore_nella_partita_non_ferma_il_servizio()
    {
        var broken = true;
        await using var server = new BridgeServer(_name, _ => broken ? throw new InvalidOperationException() : Task.FromResult(0));
        Assert.Equal(1, await BridgeClient.RunAsync(_name, Wait, TimeSpan.Zero));
        broken = false;
        Assert.Equal(0, await BridgeClient.RunAsync(_name, Wait, TimeSpan.Zero));
    }

    [Fact]
    public async Task Senza_SuperExp_aperto_il_ponte_termina_con_un_errore() =>
        Assert.Equal(1, await BridgeClient.RunAsync(_name, TimeSpan.FromMilliseconds(200), TimeSpan.Zero));

    [Fact]
    public async Task Vive_abbastanza_perche_Apollo_non_lo_creda_staccato()
    {
        await using var server = new BridgeServer(_name, _ => Task.FromResult(0));
        var started = DateTime.UtcNow;
        await BridgeClient.RunAsync(_name, Wait, TimeSpan.FromMilliseconds(700));
        Assert.True(DateTime.UtcNow - started >= TimeSpan.FromMilliseconds(690));
    }
}
