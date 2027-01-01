using SuperExp.Core.Launchers;
using SuperExp.Core.Xbox;

namespace SuperExp.Core.Tests;

public sealed class LaunchersTests : IDisposable
{
    private readonly string _root = Directory.CreateTempSubdirectory("superexp").FullName;
    public void Dispose() => Directory.Delete(_root, true);

    private string Folder(string name, string? file = null, string content = "")
    {
        var folder = Directory.CreateDirectory(Path.Combine(_root, name)).FullName;
        if (file is not null) File.WriteAllText(Path.Combine(folder, file), content);
        return folder;
    }

    private static InstalledProgram Program(string? folder, string? uninstall, string name = "Gioco", string key = "chiave") => new(key, name, null, folder, uninstall);

    private LauncherGame? BattleNet(string uid) => ProgramLibrary.Scan(
    [
        Program(Folder("Battle.net", "Battle.net.exe"), "", "Battle.net"),
        Program(Folder("Gioco"), $@"""C:\ProgramData\Battle.net\Agent\Blizzard Uninstaller.exe"" --lang=itIT --uid={uid} --displayname=""Gioco"""),
    ]).SingleOrDefault();

    [Theory]
    [InlineData("fenris", "--exec=\"launch Fen\"")]
    [InlineData("hs_beta", "--exec=\"launch WTCG\"")]
    [InlineData("diablo3_itit", "--exec=\"launch D3\"")]
    [InlineData("wow_classic", "--game=wow_classic")]
    [InlineData("wow_beta", "--game=wow_beta")]
    public void Battle_net_avvia_il_gioco_giusto_o_ne_apre_la_pagina(string uid, string arguments)
    {
        var game = BattleNet(uid)!;
        Assert.Equal(($"battlenet:{uid}", arguments), (game.Id, game.Arguments));
        Assert.Equal(Path.Combine(_root, "Battle.net", "Battle.net.exe"), game.Open);
        Assert.Equal(game.Open, game.Client);
    }

    [Fact]
    public void Rockstar_si_avvia_con_la_cartella_del_gioco()
    {
        var folder = Folder("GTA");
        var launcher = Folder("Launcher", "Launcher.exe");
        var game = Assert.Single(ProgramLibrary.Scan(
        [
            Program(launcher, $@"""{launcher}\uninstall.exe""", "Rockstar Games Launcher"),
            Program(folder, $@"""{launcher}\Launcher.exe"" -enableFullMode -uninstall=gta5", "Grand Theft Auto V"),
        ]));
        Assert.Equal(("rockstar:gta5", "Grand Theft Auto V", $"-launchTitleInFolder \"{folder}\""), (game.Id, game.Title, game.Arguments));
    }

    [Fact]
    public void Riot_si_avvia_dal_suo_client()
    {
        var client = Path.Combine(Folder("Riot Client", "RiotClientServices.exe"), "RiotClientServices.exe");
        var game = Assert.Single(ProgramLibrary.Scan([Program(Folder("VALORANT"), $"\"{client}\" --uninstall-product=valorant --uninstall-patchline=live", "VALORANT")]));
        Assert.Equal(("riot:valorant", client, "--launch-product=valorant --launch-patchline=live"), (game.Id, game.Open, game.Arguments));
    }

    [Fact]
    public void Amazon_si_avvia_con_il_suo_indirizzo()
    {
        var game = Assert.Single(ProgramLibrary.Scan([Program(Folder("Gioco"), @"C:\Giochi\__InstallData__\Amazon Game Remover.exe -m Game -p 06ef4e5a-11aa")]));
        Assert.Equal(("amazon:06ef4e5a-11aa", "amazon-games://play/06ef4e5a-11aa"), (game.Id, game.Open));
    }

    [Fact]
    public void Americas_avvia_GTA6_dal_launcher_e_sorveglia_solo_il_gioco()
    {
        var folder = Folder("GTA VI", "AmericasLauncher.exe");
        Directory.CreateDirectory(Path.Combine(folder, "game"));
        File.WriteAllText(Path.Combine(folder, "game", "game_scarlett_master.exe"), "");
        var game = Assert.Single(ProgramLibrary.Scan([Program(folder, "unins000.exe", "Grand Theft Auto VI")]));
        Assert.Equal(("americas:gta6", "Grand Theft Auto VI", Path.Combine(folder, "game"), Path.Combine(folder, "AmericasLauncher.exe")),
            (game.Id, game.Title, game.InstallPath, game.Open));
        Assert.Null(game.Client);
        Assert.Equal(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "vodka-continued", "vodka-continued.exe"), game.RuntimeProgram);
        Assert.True(game.Owns(game.RuntimeProgram));
        Assert.True(game.Owns(Path.Combine(folder, "game", "game_scarlett_master.exe")));
        Assert.False(game.Owns(Path.Combine(folder, "AmericasLauncher.exe")));
        Assert.Equal((Path.Combine(folder, "game", "xbs_logo_480.png"), Path.Combine(folder, "game", "xbs_splash.png"), Path.Combine(folder, "game", "xbs_logo_store.png")),
            (game.Artwork!.Cover, game.Artwork.Hero, game.Artwork.Logo));
    }

    [Fact]
    public void Americas_senza_il_programma_del_gioco_non_entra_nel_catalogo() =>
        Assert.Empty(ProgramLibrary.Scan([Program(Folder("GTA VI", "AmericasLauncher.exe"), "unins000.exe", "Grand Theft Auto VI")]));

    [Fact]
    public void I_programmi_che_non_sono_giochi_restano_fuori() => Assert.Empty(ProgramLibrary.Scan(
    [
        Program(Folder("Editor"), "\"C:\\Editor\\uninstall.exe\" /S"), Program(Folder("Muto"), null), Program(null, "x --uid=wow"),
        Program(Folder("Senza client"), "Battle.net --uid=wow "), Program(Path.Combine(_root, "assente"), "Amazon Game Remover.exe -m Game -p 1"),
    ]));

    [Fact]
    public void Ubisoft_prende_il_titolo_dai_programmi_o_dalla_cartella()
    {
        var games = UbisoftLibrary.Scan([("635", Folder("R6")), ("720", Folder("Altro gioco")), ("x", Folder("R6")), ("1", null)], [Program(null, null, "Rainbow Six", "Uplay Install 635")]);
        Assert.Equal([("ubisoft:635", "Rainbow Six", "uplay://launch/635/0"), ("ubisoft:720", "Altro gioco", "uplay://launch/720/0")], games.Select(g => (g.Id, g.Title, g.Open)));
    }

    private const string Info = """{"gameId":"10","rootGameId":"ROOT","name":"Mago","playTasks":[{"type":"URLTask","link":"x"},{"type":"FileTask","path":"bin\\altro.exe"},{"type":"FileTask","isPrimary":true,"path":"PROGRAMMA","arguments":"-vai"}]}""";

    private IReadOnlyList<LauncherGame> Gog(string root = "10", string program = "mago.exe", bool galaxy = false)
    {
        var folder = Folder("Mago", "mago.exe");
        File.WriteAllText(Path.Combine(folder, "goggame-10.info"), Info.Replace("ROOT", root).Replace("PROGRAMMA", program));
        List<InstalledProgram> programs = [Program(folder, "unins000.exe", key: "10_is1")];
        if (galaxy) programs.Add(Program(Folder("Galaxy", "GalaxyClient.exe"), "", "GOG GALAXY"));
        return GogLibrary.Scan(programs);
    }

    [Fact]
    public void GOG_senza_Galaxy_apre_il_gioco()
    {
        var game = Assert.Single(Gog());
        Assert.Equal(("gog:10", "Mago", Path.Combine(_root, "Mago", "mago.exe"), "-vai"), (game.Id, game.Title, game.Open, game.Arguments));
    }

    [Fact]
    public void GOG_con_Galaxy_passa_da_Galaxy() =>
        Assert.Equal($"/command=runGame /gameId=10 /path=\"{Path.Combine(_root, "Mago")}\"", Assert.Single(Gog(galaxy: true)).Arguments);

    [Fact]
    public void GOG_ignora_le_aggiunte_e_i_programmi_fuori_dalla_cartella()
    {
        Assert.Empty(Gog(root: "9"));
        Assert.Empty(Gog(program: @"..\\altrove.exe"));
    }

    [Fact]
    public void Un_gioco_aggiunto_a_mano_resta_tra_un_avvio_e_l_altro()
    {
        var file = Path.Combine(_root, "manuali.json");
        var program = Path.Combine(Folder("Mio", "mio.exe"), "mio.exe");
        var library = new ManualLibrary(file);
        var id = library.Add(program, " Mio gioco ")!;
        Assert.Equal(id, library.Add(program, "Di nuovo"));
        Assert.True(library.Rename(id, "Nuovo nome"));
        Assert.False(library.Rename(id, " "));
        var game = Assert.Single(new ManualLibrary(file).Scan());
        Assert.Equal((id, "Nuovo nome", program, Path.Combine(_root, "Mio")), (game.Id, game.Title, game.Open, game.InstallPath));
        Assert.True(library.Remove(id));
        Assert.Empty(new ManualLibrary(file).Scan());
    }

    [Fact]
    public void A_mano_si_aggiungono_solo_programmi_che_esistono()
    {
        var library = new ManualLibrary(Path.Combine(_root, "manuali.json"));
        Assert.Null(library.Add(Path.Combine(Folder("Mio", "note.txt"), "note.txt"), "Note"));
        Assert.Null(library.Add(Path.Combine(_root, "assente.exe"), "Assente"));
        Assert.Empty(library.Scan());
    }

    [Theory]
    [InlineData("Valorant", "B")]
    [InlineData("League of Legends", "C")]
    [InlineData("League", null)]
    [InlineData("™", null)]
    public void Nel_negozio_Microsoft_vale_solo_lo_stesso_titolo(string title, string? expected) => Assert.Equal(expected, MicrosoftStore.ParseSearch(
        """{"Results":[{"Products":[{"ProductId":"A","Title":"VALORANT: guida"},{"ProductId":"B","Title":"VALORANT per PC"}]},{"Products":[{"ProductId":"C","Title":"League of Legends™"}]}]}""", title));
}
