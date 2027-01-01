using SuperExp.Core.Apollo;

namespace SuperExp.Core.Tests;

public class ApolloConfigTests
{
    private const string Mine = "port = 47989\nnvenc_preset = 4\nglobal_prep_cmd = [{\"do\":\"a = b\"}]\n";

    [Fact]
    public void Senza_scelte_non_cambia_nulla() => Assert.Empty(ApolloConfig.Changes(Mine, null, new()));

    [Fact]
    public void Dice_solo_che_cosa_manca() =>
        Assert.Equal(new Dictionary<string, string?> { ["fec_percentage"] = "35", ["max_bitrate"] = "42000" },
            ApolloConfig.Changes(Mine, null, new(LossProtection: 35, MaxMbps: 42)));

    [Fact]
    public void Quello_che_c_e_gia_non_si_riscrive() =>
        Assert.Empty(ApolloConfig.Changes("fec_percentage=35   # mio\r\nmax_bitrate = 42000\r\n", null, new(35, 42)));

    [Fact]
    public void La_codifica_vale_per_ogni_scheda_video() =>
        Assert.Equal(new Dictionary<string, string?> { ["nvenc_preset"] = "5", ["qsv_preset"] = "slower", ["amd_quality"] = "quality" },
            ApolloConfig.Changes("", null, new(Encoder: EncoderEffort.Accurate)));

    [Fact]
    public void Tornare_indietro_rimette_i_valori_di_prima() =>
        Assert.Equal(new Dictionary<string, string?> { ["fec_percentage"] = null, ["nvenc_preset"] = "4" },
            ApolloConfig.Changes("nvenc_preset = 1\nfec_percentage = 50\n", Mine, new()));

    [Fact]
    public void Una_riga_ripetuta_vale_la_prima_volta() =>
        Assert.Empty(ApolloConfig.Changes("fec_percentage = 35\nfec_percentage = 10\n", null, new(35)));

    [Theory]
    [InlineData(4, null)]
    [InlineData(81, null)]
    [InlineData(null, 0)]
    [InlineData(null, 501)]
    public void Fuori_misura_non_si_accetta(int? protection, int? mbps) => Assert.False(new StreamTuning(protection, mbps).IsValid);

    // Di base Apollo lascia accesi i monitor del PC, e il gioco si apre lì: alla TV arriva uno schermo vuoto.
    [Theory]
    [InlineData("")]
    [InlineData("port = 47989\n")]
    [InlineData("dd_configuration_option = disabled\nport = 47989\n")]
    [InlineData("  dd_configuration_option=verify_only\r\nport = 47989\r\n")]
    [InlineData("dd_configuration_option = ensure_active")]
    public void Durante_il_gioco_resta_acceso_solo_lo_schermo_trasmesso(string before)
    {
        var after = ApolloConfig.OnlyStreamedScreen(before)!;
        var lines = after.Split('\n', StringSplitOptions.TrimEntries);
        Assert.Equal(["dd_configuration_option = ensure_only_display"], lines.Where(l => l.StartsWith("dd_configuration_option")));
        Assert.Contains("dd_config_revert_on_disconnect = enabled", lines);
        Assert.Equal(before.Contains("port"), lines.Contains("port = 47989"));
        Assert.Null(ApolloConfig.OnlyStreamedScreen(after));
    }

    [Theory]
    [InlineData("dd_configuration_option = ensure_only_display\n")]
    [InlineData("dd_configuration_option = ensure_primary\n")]
    public void Chi_ha_gia_scelto_che_il_gioco_vada_sullo_schermo_trasmesso_non_si_tocca(string before) =>
        Assert.Null(ApolloConfig.OnlyStreamedScreen(before));

    [Fact]
    public void Se_lo_schermo_del_PC_torna_lo_decide_chi_lo_ha_gia_scritto()
    {
        var after = ApolloConfig.OnlyStreamedScreen("dd_config_revert_on_disconnect = disabled\n")!;
        Assert.Contains("dd_config_revert_on_disconnect = disabled", after);
        Assert.DoesNotContain("enabled", after);
    }
}
