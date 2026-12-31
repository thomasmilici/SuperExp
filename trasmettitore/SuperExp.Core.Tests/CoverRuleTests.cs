using SuperExp.Core.Sessions;

namespace SuperExp.Core.Tests;

/// <summary>La copertura serve a chi guarda la TV, non a chi torna alla scrivania con il gioco ancora aperto.</summary>
public class CoverRuleTests
{
    private static readonly DateTimeOffset Start = new(2026, 1, 1, 0, 0, 0, TimeSpan.Zero);
    private readonly CoverRule _rule = new(Start);

    [Fact]
    public void Copre_mentre_lo_streaming_deve_ancora_partire() => Assert.True(_rule.Covers(Start.AddSeconds(5), streaming: false));

    [Fact]
    public void Copre_durante_lo_streaming() => Assert.True(_rule.Covers(Start.AddMinutes(20), streaming: true));

    [Fact]
    public void Libera_lo_schermo_quando_la_TV_si_scollega()
    {
        _rule.Covers(Start.AddSeconds(5), streaming: true);
        Assert.True(_rule.Covers(Start.AddSeconds(6), streaming: false)); // potrebbe essere un'interruzione breve
        Assert.False(_rule.Covers(Start.AddSeconds(10), streaming: false));
    }

    [Fact]
    public void Torna_a_coprire_quando_si_riprende()
    {
        _rule.Covers(Start.AddSeconds(5), streaming: true);
        _rule.Covers(Start.AddSeconds(6), streaming: false);
        _rule.Covers(Start.AddSeconds(20), streaming: false);
        Assert.True(_rule.Covers(Start.AddSeconds(21), streaming: true));
    }

    [Fact]
    public void Se_lo_streaming_non_parte_mai_libera_lo_schermo() => Assert.False(_rule.Covers(Start.AddSeconds(61), streaming: false));
}
