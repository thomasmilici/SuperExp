using SuperExp.Core.Ea;
using SuperExp.Core.Launchers;

namespace SuperExp.Core.Tests;

public sealed class EaLibraryTests : IDisposable
{
    private readonly string _root = Directory.CreateTempSubdirectory("superexp").FullName;
    public void Dispose() => Directory.Delete(_root, true);

    private string Game(string folder, string xml)
    {
        var path = Path.Combine(_root, folder);
        Directory.CreateDirectory(Path.Combine(path, "__Installer"));
        File.WriteAllText(Path.Combine(path, "__Installer", "installerdata.xml"), xml);
        return path;
    }

    private static IReadOnlyList<LauncherGame> Scan(params string[] folders) =>
        EaLibrary.Scan(folders.Select(f => new InstalledProgram("{GUID}", "Gioco", "EA", f, @"""C:\Program Files\Common Files\EAInstaller\Gioco\Cleanup.exe"" uninstall_game")));

    private static string Manifest(string ids, string titles = """<gameTitle locale="it_IT">Gioco in italiano</gameTitle><gameTitle locale="en_US">Game</gameTitle>""") =>
        $"""<?xml version="1.0" encoding="utf-8"?><DiPManifest version="4.0"><contentIDs>{ids}</contentIDs><gameTitles>{titles}</gameTitles></DiPManifest>""";

    [Fact]
    public void Riconosce_un_gioco_installato_dall_app_EA()
    {
        var folder = Game("Gioco", Manifest("<contentID>194908</contentID>"));
        var game = Assert.Single(Scan(folder + Path.DirectorySeparatorChar));
        Assert.Equal("ea:194908", game.Id);
        Assert.Equal("Game", game.Title);
        Assert.Equal(folder, game.InstallPath);
        Assert.Equal("origin2://game/launch/?offerIds=194908", game.Open);
    }

    [Fact]
    public void Legge_anche_i_manifest_piu_vecchi()
    {
        var folder = Game("Vecchio", """
            <game gameVersion="1.0"><contentIDs><contentID>1001</contentID><contentID>1002</contentID></contentIDs>
            <metadata><localeInfo locale="en_US"><title>Old &amp; Gold</title></localeInfo></metadata></game>
            """);
        var game = Assert.Single(Scan(folder));
        Assert.Equal(("ea:1001", "Old & Gold"), (game.Id, game.Title));
        Assert.Equal("origin2://game/launch/?offerIds=1001,1002", game.Open);
    }

    [Fact]
    public void Un_gioco_rovinato_o_disinstallato_non_nasconde_gli_altri()
    {
        var good = Game("Buono", Manifest("<contentID>1</contentID>"));
        var broken = Game("Rovinato", "<DiPManifest>");
        var empty = Directory.CreateDirectory(Path.Combine(_root, "Vuoto")).FullName;
        Assert.Equal(["ea:1"], Scan(broken, empty, Path.Combine(_root, "Assente"), "", "relativo", good, good).Select(g => g.Id));
    }

    [Theory]
    [InlineData("<contentID>1&amp;cmdParams=-altro</contentID>")]
    [InlineData("<contentID>1 2</contentID>")]
    [InlineData("<contentID></contentID>")]
    [InlineData("")]
    public void Rifiuta_identificativi_che_cambierebbero_il_comando(string ids) =>
        Assert.Empty(Scan(Game("Strano", Manifest(ids))));

    [Fact]
    public void Senza_titolo_non_e_un_gioco_da_mostrare() =>
        Assert.Empty(Scan(Game("Anonimo", Manifest("<contentID>1</contentID>", ""))));

    [Fact]
    public void Un_gioco_EA_installato_da_Steam_lo_gestisce_Steam() =>
        Assert.Empty(EaLibrary.Scan([new InstalledProgram("Steam App 1", "Gioco", "EA", Game("Gioco", Manifest("<contentID>1</contentID>")), "steam.exe steam://uninstall/1")]));
}
