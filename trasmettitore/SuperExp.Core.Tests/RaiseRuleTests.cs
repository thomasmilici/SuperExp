using SuperExp.Core.Sessions;

namespace SuperExp.Core.Tests;

public class RaiseRuleTests
{
    private static readonly DateTimeOffset Start = new(2026, 1, 1, 0, 0, 0, TimeSpan.Zero);
    private readonly RaiseRule _rule = new();

    private bool At(double seconds, bool covered = true, bool behind = true) => _rule.Raises(Start.AddSeconds(seconds), covered, behind);

    [Fact]
    public void Porta_avanti_il_gioco_rimasto_dietro() => Assert.True(At(0));

    [Fact]
    public void Riprova_una_volta_al_secondo()
    {
        Assert.True(At(0));
        Assert.False(At(0.25));
        Assert.False(At(0.75));
        Assert.True(At(1));
    }

    [Fact]
    public void Non_ruba_lo_schermo_a_chi_e_alla_scrivania() => Assert.False(At(0, covered: false));

    [Fact]
    public void Se_il_gioco_non_ha_ancora_una_finestra_aspetta()
    {
        Assert.False(At(0, behind: false));
        Assert.True(At(0.25));
    }
}
