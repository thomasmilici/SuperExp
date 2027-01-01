using System.Text.Json.Nodes;
using SuperExp.Core.Apollo;

namespace SuperExp.Core.Tests;

public sealed class ApolloPasswordTests
{
    private const string State = """
        {"username":"io","salt":"vecchio","password":"vecchia","root":{"uniqueid":"abc","named_devices":[
          {"name":"TV","cert":"-----BEGIN+/=\n","perm":117448448,"enable_legacy_ordering":true,"display_mode":""}]}}
        """;

    [Fact]
    public void L_impronta_e_quella_che_calcola_Apollo() =>
        // Calcolata a parte, con Python: SHA-256 letto dall'ultimo byte, come fa util::hex in Apollo 0.4.6.
        Assert.Equal("7D74A1E39A1CC9D26A295184512C67A01C5096C6F19E26E4CE9F6C6F14E27890", ApolloPassword.Seal("una password di prova", "ABCDEFGHIJKLMNOP"));

    [Fact]
    public void Cambia_solo_la_password_e_i_dispositivi_restano_identici()
    {
        var (login, salt, seal) = ApolloPassword.Create();
        var after = JsonNode.Parse(ApolloPassword.Replace(State, salt, seal))!;
        Assert.Equal(login.Name, (string?)after["username"]);
        Assert.Equal(ApolloPassword.Seal(login.Password, (string)after["salt"]!), (string?)after["password"]);
        Assert.Equal(JsonNode.Parse(State)!["root"]!.ToJsonString(), after["root"]!.ToJsonString());
    }

    [Theory]
    [InlineData("corto", null)]
    [InlineData(null, "non un'impronta")]
    [InlineData("0123456789ABCDEF\n", null)]
    public void Rifiuta_valori_che_non_ha_creato_lei(string? salt, string? seal)
    {
        var good = ApolloPassword.Create();
        Assert.Throws<FormatException>(() => ApolloPassword.Replace(State, salt ?? good.Salt, seal ?? good.Seal));
    }

    [Theory]
    [InlineData("")]
    [InlineData("[]")]
    [InlineData("{\"username\":")]
    public void Un_file_rovinato_non_si_sovrascrive(string state)
    {
        var (_, salt, seal) = ApolloPassword.Create();
        Assert.Throws<FormatException>(() => ApolloPassword.Replace(state, salt, seal));
    }

    [Theory]
    [InlineData("port = 47989\n", "sunshine_state.json")]
    [InlineData("file_state = altro.json\n", "altro.json")]
    [InlineData("file_state = altro.json\r\ncredentials_file = segreti.json\r\n", "segreti.json")]
    [InlineData("# credentials_file = no.json", "sunshine_state.json")]
    public void Trova_il_file_della_password(string settings, string expected) =>
        Assert.Equal(Path.Combine("cartella", expected), ApolloPassword.FileIn(settings, "cartella"));
}
