using SuperExp.Core.Sessions;

namespace SuperExp.Core.Tests;

public class GameSessionTests
{
    private static readonly DateTimeOffset T0 = new(2027, 1, 1, 0, 0, 0, TimeSpan.Zero);
    private readonly GameSession _s = new(T0);
    private SessionState At(double sec, bool running, bool front = false) => _s.Update(new(T0.AddSeconds(sec), running, front));

    [Fact]
    public void Flusso_normale()
    {
        Assert.Equal(SessionState.Starting, At(1, false));
        Assert.Equal(SessionState.Starting, At(5, true));
        Assert.Equal(SessionState.Ready, At(9, true, true));
        Assert.Equal(SessionState.Ready, At(3600, true, false)); // Alt+Tab non riporta all'attesa
        Assert.Equal(SessionState.Ready, At(3601, false));
        Assert.Equal(SessionState.Exited, At(3604, false));
    }

    [Fact]
    public void Il_passaggio_da_launcher_a_gioco_non_e_una_chiusura()
    {
        At(5, true);
        Assert.Equal(SessionState.Starting, At(6, false));
        Assert.Equal(SessionState.Starting, At(14, false));
        Assert.Equal(SessionState.Starting, At(15, true));
        Assert.Equal(SessionState.Ready, At(20, true, true));
    }

    [Fact]
    public void Se_si_chiude_prima_di_comparire_la_sessione_finisce()
    {
        At(5, true);
        At(6, false);
        Assert.Equal(SessionState.Exited, At(16, false));
    }

    [Fact]
    public void Dopo_due_minuti_serve_attenzione_ma_puo_ancora_partire()
    {
        Assert.Equal(SessionState.NeedsAttention, At(120, false));
        Assert.Equal(SessionState.NeedsAttention, At(125, true));
        Assert.Equal(SessionState.Ready, At(130, true, true));
    }

    [Fact]
    public void Exited_e_definitivo()
    {
        At(1, true, true); At(2, false); At(5, false);
        Assert.Equal(SessionState.Exited, At(6, true, true));
    }
}
