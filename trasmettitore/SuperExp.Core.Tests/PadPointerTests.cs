using SuperExp.Core.Pad;

namespace SuperExp.Core.Tests;

/// <summary>Dal divano si usa un launcher fatto per il mouse: il controller diventa puntatore e tastiera.</summary>
public class PadPointerTests
{
    private DateTimeOffset _now = new(2027, 1, 1, 0, 0, 0, TimeSpan.Zero);
    private PadPointer _pad = new(on: true, screenHeight: 1000);

    private List<PadAction> After(int ms, PadState state)
    {
        _now += TimeSpan.FromMilliseconds(ms);
        return [.. _pad.Update(state, _now)];
    }

    private static PadState Hold(PadButtons buttons) => new(buttons, 0, 0, 0);

    /// <summary>Preme e lascia, come fa un dito.</summary>
    private List<PadAction> Press(PadButtons button) => [.. After(20, default), .. After(20, Hold(button)), .. After(20, default)];

    [Fact]
    public void La_levetta_a_fondo_attraversa_lo_schermo_in_circa_un_secondo()
    {
        After(0, default);
        var moved = Enumerable.Range(0, 50).SelectMany(_ => After(20, new PadState(0, 1, 0, 0))).OfType<PadAction.Move>().ToList();
        Assert.InRange(moved.Sum(m => m.X), 800, 1200);
        Assert.Equal(0, moved.Sum(m => m.Y));
    }

    [Fact]
    public void Verso_l_alto_il_puntatore_sale()
    {
        After(0, default);
        Assert.True(Assert.IsType<PadAction.Move>(Assert.Single(After(20, new PadState(0, 0, 1, 0)))).Y < 0);
    }

    [Fact]
    public void Una_levetta_appena_storta_non_muove_nulla()
    {
        After(0, default);
        Assert.Empty(Enumerable.Range(0, 50).SelectMany(_ => After(20, new PadState(0, .12, -.12, .12))));
    }

    [Fact]
    public void Un_movimento_lento_non_si_perde_negli_arrotondamenti()
    {
        After(0, default);
        Assert.NotEmpty(Enumerable.Range(0, 50).SelectMany(_ => After(5, new PadState(0, .3, 0, 0))));
    }

    [Fact]
    public void Dopo_una_pausa_del_PC_il_puntatore_non_salta()
    {
        After(0, default);
        Assert.True(((PadAction.Move)Assert.Single(After(5000, new PadState(0, 1, 0, 0)))).X < 200);
    }

    [Fact]
    public void A_tiene_premuto_il_mouse_finche_non_si_lascia()
    {
        After(0, default);
        Assert.Equal([new PadAction.Click(true)], After(20, Hold(PadButtons.A)));
        Assert.Empty(After(20, Hold(PadButtons.A)));
        Assert.Equal([new PadAction.Click(false)], After(20, default));
    }

    [Theory]
    [InlineData(PadButtons.B, PadKey.Escape)]
    [InlineData(PadButtons.Start, PadKey.Enter)]
    [InlineData(PadButtons.Down, PadKey.Down)]
    public void Gli_altri_tasti_valgono_come_sulla_tastiera(PadButtons button, PadKey key) => Assert.Equal([new PadAction.Press(key)], Press(button));

    [Fact]
    public void L1_torna_alla_pagina_prima() => Assert.Equal([new PadAction.Back()], Press(PadButtons.LeftShoulder));

    [Fact]
    public void La_levetta_destra_scorre_la_pagina()
    {
        After(0, default);
        Assert.True(Enumerable.Range(0, 20).SelectMany(_ => After(20, new PadState(0, 0, 0, -1))).OfType<PadAction.Scroll>().Sum(s => s.Amount) < 0);
    }

    [Fact]
    public void Il_tasto_ancora_premuto_dalla_console_non_conta()
    {
        Assert.Empty(After(0, Hold(PadButtons.A)));
        Assert.Empty(After(20, default));
        Assert.Equal([new PadAction.Click(true)], After(20, Hold(PadButtons.A)));
    }

    [Fact]
    public void Una_direzione_tenuta_premuta_si_ripete()
    {
        After(0, default);
        Assert.Single(After(20, Hold(PadButtons.Down)));
        Assert.Empty(After(300, Hold(PadButtons.Down)));
        Assert.Single(After(120, Hold(PadButtons.Down)));
        Assert.Single(After(120, Hold(PadButtons.Down)));
    }

    [Fact]
    public void Un_launcher_fatto_per_il_controller_lo_riceve_da_solo_finche_non_si_preme_la_levetta()
    {
        _pad = new PadPointer(on: false, screenHeight: 1000);
        Assert.Empty(Press(PadButtons.A));
        Assert.Empty(Press(PadButtons.Y));
        Assert.Empty(Press(PadButtons.LeftStick));
        Assert.True(_pad.On);
        Assert.Equal(2, Press(PadButtons.A).Count);
        Press(PadButtons.LeftStick);
        Assert.False(_pad.On);
        Assert.Empty(Press(PadButtons.A));
    }

    [Fact]
    public void Se_davanti_arriva_altro_il_mouse_si_lascia()
    {
        After(0, default);
        After(20, Hold(PadButtons.A));
        Assert.Equal([new PadAction.Click(false)], _pad.Release());
        Assert.Empty(_pad.Release());
        Assert.Empty(After(20, Hold(PadButtons.A))); // e per ricominciare va premuto di nuovo
    }

    [Fact]
    public void Y_apre_la_tastiera_e_B_la_chiude()
    {
        Assert.Empty(Press(PadButtons.Y));
        Assert.NotNull(_pad.Keyboard);
        Assert.Empty(Press(PadButtons.B));
        Assert.Null(_pad.Keyboard);
    }

    [Fact]
    public void Con_la_tastiera_aperta_si_scrive()
    {
        Press(PadButtons.Y);
        Assert.Equal([new PadAction.Type('g')], Press(PadButtons.A));
        Press(PadButtons.Right);
        Press(PadButtons.Up);
        Assert.Equal([new PadAction.Type('y')], Press(PadButtons.A));
        Assert.Equal([new PadAction.Type(' ')], Press(PadButtons.Y));
        Assert.Equal([new PadAction.Press(PadKey.Backspace)], Press(PadButtons.X));
        Assert.Equal([new PadAction.Press(PadKey.Enter)], Press(PadButtons.Start));
    }

    [Fact]
    public void Con_la_tastiera_aperta_la_levetta_sceglie_i_tasti()
    {
        Press(PadButtons.Y);
        Assert.Empty(After(20, new PadState(0, 1, 0, 0)));
        After(20, default);
        Assert.Equal([new PadAction.Type('h')], Press(PadButtons.A));
    }

    [Fact]
    public void Le_maiuscole_valgono_per_una_lettera_sola()
    {
        Press(PadButtons.Y);
        Press(PadButtons.LeftShoulder);
        Assert.Equal([new PadAction.Type('G')], Press(PadButtons.A));
        Assert.Equal([new PadAction.Type('g')], Press(PadButtons.A));
    }

    [Fact]
    public void Ogni_carattere_di_una_password_si_puo_scrivere()
    {
        var all = new HashSet<char>();
        foreach (var (shift, symbols) in new[] { (false, false), (true, false), (false, true) })
            all.UnionWith(ScreenKeyboard.Keys(shift, symbols).SelectMany(row => row));
        Assert.Empty(Enumerable.Range('!', '~' - '!' + 1).Select(c => (char)c).Except(all));
    }

    [Fact]
    public void Le_righe_hanno_tutte_gli_stessi_tasti_e_dal_bordo_si_ricomincia()
    {
        Assert.All([.. ScreenKeyboard.Keys(false, false), .. ScreenKeyboard.Keys(true, false), .. ScreenKeyboard.Keys(false, true)], row => Assert.Equal(10, row.Length));
        Press(PadButtons.Y);
        for (var i = 0; i < 10; i++) Press(PadButtons.Right);
        for (var i = 0; i < 4; i++) Press(PadButtons.Down);
        Assert.Equal([new PadAction.Type('g')], Press(PadButtons.A));
    }
}
