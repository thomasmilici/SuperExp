using SuperExp.Core.Steam;

namespace SuperExp.Core.Tests;

public class VdfTests
{
    [Fact]
    public void Legge_valori_annidati_ed_escape()
    {
        var root = Vdf.Parse("""
            // commento
            "libraryfolders"
            {
                "0" { "path" "C:\\Giochi\\Steam" "label" "un \"nome\"" }
            }
            """);
        var folder = root["libraryfolders"]!["0"]!;
        Assert.Equal(@"C:\Giochi\Steam", folder["path"]!.Value);
        Assert.Equal("un \"nome\"", folder["label"]!.Value);
    }

    [Fact]
    public void Le_chiavi_ignorano_maiuscole() =>
        Assert.Equal("7", Vdf.Parse("\"AppState\" { \"AppID\" \"7\" }")["appstate"]!["appid"]!.Value);

    [Theory]
    [InlineData("\"a\" {")]
    [InlineData("\"a\" \"b")]
    [InlineData("}")]
    [InlineData("\"a\"")]
    public void Un_file_troncato_e_un_errore(string text) =>
        Assert.Throws<FormatException>(() => Vdf.Parse(text));
}
