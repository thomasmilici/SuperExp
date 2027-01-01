using System.Text.Json.Nodes;
using SuperExp.Core.Apollo;

namespace SuperExp.Core.Tests;

public class ApolloAppsTests
{
    private const string Bridge = @"""C:\App\SuperExp.exe"" ponte";
    private const string Existing = """
        {
          "env": { "PATH": "$(PATH);C:\\Strumenti" },
          "apps": [ { "name": "Desktop", "image-path": "desktop.png", "sconosciuto": 3 } ],
          "version": 2
        }
        """;

    private static JsonObject Entry(string json) =>
        JsonNode.Parse(json)!["apps"]!.AsArray().Single(a => (string?)a!["name"] == "SuperExp")!.AsObject();

    [Fact]
    public void Aggiunge_la_voce_e_lascia_intatto_il_resto()
    {
        var result = ApolloApps.AddSuperExp(Existing, Bridge)!;
        Assert.Equal(Bridge, (string?)Entry(result)["cmd"]);
        var root = JsonNode.Parse(result)!;
        Assert.Equal(2, root["apps"]!.AsArray().Count);
        root["apps"]!.AsArray().RemoveAt(1);
        Assert.True(JsonNode.DeepEquals(JsonNode.Parse(Existing), root));
    }

    [Fact]
    public void Chiude_la_sessione_con_il_ponte_e_usa_lo_schermo_virtuale()
    {
        var entry = Entry(ApolloApps.AddSuperExp(Existing, Bridge)!);
        Assert.False((bool)entry["auto-detach"]!);
        Assert.False((bool)entry["wait-all"]!);
        Assert.True((bool)entry["virtual-display"]!);
        Assert.False((bool)entry["elevated"]!);
    }

    [Fact]
    public void Se_la_TV_si_scollega_la_sessione_finisce_e_torna_lo_schermo_del_PC()
    {
        var root = JsonNode.Parse(ApolloApps.AddSuperExp(Existing, Bridge)!)!;
        Assert.True((bool)root["apps"]!.AsArray()[1]!["terminate-on-pause"]!);
        // Chi ha preparato il PC con una versione precedente ha la voce vecchia: va riscritta.
        root["apps"]!.AsArray()[1]!["terminate-on-pause"] = false;
        Assert.False(ApolloApps.HasSuperExp(root.ToJsonString(), Bridge));
    }

    [Fact]
    public void La_voce_ha_un_identificativo_altrimenti_Apollo_rifiuta_l_elenco() =>
        Assert.True(Guid.TryParse((string?)Entry(ApolloApps.AddSuperExp(Existing, Bridge)!)["uuid"], out _));

    [Fact]
    public void Se_la_voce_e_gia_giusta_non_cambia_nulla() =>
        Assert.Null(ApolloApps.AddSuperExp(ApolloApps.AddSuperExp(Existing, Bridge)!, Bridge));

    [Fact]
    public void Aggiorna_la_voce_e_conserva_i_dati_messi_da_Apollo()
    {
        var root = JsonNode.Parse(ApolloApps.AddSuperExp(Existing, Bridge)!)!;
        root["apps"]!.AsArray()[1]!["uuid"] = "ABC";
        var result = ApolloApps.AddSuperExp(root.ToJsonString(), @"""D:\Nuova\SuperExp.exe"" ponte")!;
        Assert.Equal("ABC", (string?)Entry(result)["uuid"]);
        Assert.Contains("Nuova", (string?)Entry(result)["cmd"]);
    }

    [Theory]
    [InlineData("")]
    [InlineData("[]")]
    [InlineData("{ rotto")]
    [InlineData("""{"env":{}}""")]
    public void Un_file_che_non_capisce_non_si_tocca(string json) =>
        Assert.Throws<FormatException>(() => ApolloApps.AddSuperExp(json, Bridge));
}
