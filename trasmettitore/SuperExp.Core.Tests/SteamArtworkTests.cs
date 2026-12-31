using SuperExp.Core.Steam;

namespace SuperExp.Core.Tests;

public sealed class SteamArtworkTests : IDisposable
{
    private readonly string _root = Directory.CreateTempSubdirectory("superexp").FullName;
    public void Dispose() => Directory.Delete(_root, true);

    private string Image(params string[] path)
    {
        var file = Path.Combine([_root, "appcache", "librarycache", .. path]);
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        File.WriteAllBytes(file, [0xFF, 0xD8, 0xFF]);
        return file;
    }

    [Fact]
    public void Trova_la_locandina_nella_cartella_del_gioco()
    {
        var file = Image("620", "library_600x900.jpg");
        Image("6200", "library_600x900.jpg");
        Assert.Equal(file, SteamArtwork.Find(_root, 620).Cover);
    }

    [Fact]
    public void Trova_la_locandina_in_una_sottocartella()
    {
        var file = Image("620", "0a1b2c", "library_600x900.jpg");
        Assert.Equal(file, SteamArtwork.Find(_root, 620).Cover);
    }

    [Fact]
    public void Trova_la_locandina_col_nome_usato_dalle_versioni_vecchie_di_Steam()
    {
        var file = Image("620_library_600x900.jpg");
        Assert.Equal(file, SteamArtwork.Find(_root, 620).Cover);
    }

    [Fact]
    public void Trova_la_locandina_vecchia_anche_se_esiste_la_cartella_nuova()
    {
        Image("620", "0a1b2c.jpg");
        var file = Image("620_library_600x900.jpg");
        Assert.Equal(file, SteamArtwork.Find(_root, 620).Cover);
    }

    [Fact]
    public void Trova_lo_sfondo_senza_confonderlo_con_quello_sfocato()
    {
        Image("620", "library_hero_blur.jpg");
        var file = Image("620", "library_hero.jpg");
        Assert.Equal(file, SteamArtwork.Find(_root, 620).Hero);
    }

    [Theory]
    [InlineData("library_capsule.jpg")]
    [InlineData("library_capsule_italian.jpg")]
    public void Trova_la_locandina_col_nome_usato_dalle_versioni_recenti_di_Steam(string name)
    {
        var file = Image("620", "0a1b2c", name);
        Assert.Equal(file, SteamArtwork.Find(_root, 620).Cover);
    }

    [Theory]
    [InlineData("620", "0a1b2c", "logo.png")]
    [InlineData("620", "logo.png")]
    public void Trova_il_logo_del_gioco(params string[] path)
    {
        var file = Image(path);
        Assert.Equal(file, SteamArtwork.Find(_root, 620).Logo);
    }

    [Fact]
    public void Lo_sfondo_sfocato_da_solo_non_vale_come_sfondo()
    {
        Image("620", "0a1b2c", "library_hero_blur.jpg");
        Assert.Null(SteamArtwork.Find(_root, 620).Hero);
    }

    [Fact]
    public void Senza_immagini_non_restituisce_nulla() =>
        Assert.Equal(new GameArtwork(null, null, null), SteamArtwork.Find(_root, 620));
}
