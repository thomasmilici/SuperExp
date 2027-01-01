using SuperExp.Core.Launchers;

namespace SuperExp.Core.Tests;

public sealed class LauncherAppsTests : IDisposable
{
    private readonly string _root = Directory.CreateTempSubdirectory("superexp").FullName;
    public void Dispose() => Directory.Delete(_root, true);

    private string Exe(string folder, string file)
    {
        Directory.CreateDirectory(Path.Combine(_root, folder));
        var path = Path.Combine(_root, folder, file);
        File.WriteAllText(path, "");
        return path;
    }

    private static IReadOnlyList<LauncherApp> Find(Dictionary<string, string>? addresses = null, params InstalledProgram[] programs) =>
        LauncherApps.Find(scheme => addresses?.GetValueOrDefault(scheme), programs);

    private static InstalledProgram Program(string name, string? folder, string? uninstall = null) => new("chiave", name, null, folder, uninstall);

    [Fact]
    public void Si_trovano_dal_programma_che_apre_i_loro_indirizzi()
    {
        var (steam, epic) = (Exe("Steam", "steam.exe"), Exe("Epic Games", "EpicGamesLauncher.exe"));
        var found = Find(new() { ["steam"] = $"\"{steam}\" -- \"%1\"", ["com.epicgames.launcher"] = $"\"{epic}\" %1" });
        Assert.Equal([("launcher:steam", "Steam"), ("launcher:epic", "Epic Games")], found.Select(l => (l.Id, l.Name)));
        Assert.Equal(epic, found[1].Open);
        Assert.Equal(Path.GetDirectoryName(epic), found[1].Folder);
    }

    [Fact]
    public void Un_percorso_con_spazi_e_senza_virgolette_si_legge_intero()
    {
        var ea = Exe("Electronic Arts App", "EALauncher.exe");
        Assert.Equal(ea, Assert.Single(Find(new() { ["origin2"] = $"{ea} \"%1\"" })).Open);
    }

    [Fact]
    public void Steam_si_apre_nella_veste_fatta_per_la_TV()
    {
        var steam = Assert.Single(Find(new() { ["steam"] = $"\"{Exe("Steam", "steam.exe")}\"" }));
        Assert.Equal(("steam://open/bigpicture", true), (steam.Open, steam.UsesPad));
    }

    [Fact]
    public void Chi_non_ha_indirizzi_si_trova_tra_i_programmi()
    {
        var battleNet = Exe("Battle.net", "Battle.net.exe");
        var riot = Exe("Riot Client", "RiotClientServices.exe");
        var found = Find(null, Program("Battle.net", Path.GetDirectoryName(battleNet)),
            Program("VALORANT", Path.Combine(_root, "VALORANT"), $"\"{riot}\" --uninstall-product=valorant --uninstall-patchline=live"));
        Assert.Equal([("launcher:battlenet", battleNet), ("launcher:riot", riot)], found.Select(l => (l.Id, l.Open)));
    }

    [Fact]
    public void Americas_si_trova_tra_i_programmi_e_si_apre_dal_suo_eseguibile()
    {
        var launcher = Exe("GTA VI", "AmericasLauncher.exe");
        var app = Assert.Single(Find(null, Program("Grand Theft Auto VI", Path.GetDirectoryName(launcher))));
        Assert.Equal(("launcher:americas", "Americas Launcher", launcher), (app.Id, app.Name, app.Open));
    }

    [Fact]
    public void Un_indirizzo_rimasto_dopo_la_disinstallazione_non_conta() =>
        Assert.Empty(Find(new() { ["goggalaxy"] = $"\"{Path.Combine(_root, "GOG", "GalaxyClient.exe")}\"", ["steam"] = "", ["uplay"] = "rundll32 x" }));

    [Theory]
    [InlineData(@"C:\Steam\steam.exe", true)]
    [InlineData(@"C:\Steam\bin\cef\steamwebhelper.exe", true)]
    [InlineData(@"C:\Steam\steamapps\common\Gioco\gioco.exe", false)]
    [InlineData(@"C:\Steam\Games\Gioco\gioco.exe", false)]
    [InlineData(@"C:\Steam\game\gioco.exe", false)]
    [InlineData(@"C:\Steam 2\steam.exe", false)]
    [InlineData(null, false)]
    public void I_giochi_dentro_la_cartella_del_launcher_non_sono_il_launcher(string? program, bool owned) =>
        Assert.Equal(owned, new LauncherApp("launcher:steam", "Steam", "steam://open/bigpicture", @"C:\Steam").Owns(program));

    [Theory]
    [InlineData("steam:620", "launcher:steam", "steam://uninstall/620")]
    [InlineData("gog:1207658924", "launcher:gog", "goggalaxy://openGameView/1207658924")]
    [InlineData("epic:Fortnite", "launcher:epic", null)]
    [InlineData("manuale:0123", "launcher:manuale", null)]
    public void Da_un_gioco_si_arriva_al_suo_launcher(string game, string launcher, string? page) =>
        Assert.Equal((launcher, page), (LauncherApps.Of(game), LauncherApps.Page(game)));

    [Fact]
    public void Un_launcher_aggiunto_a_mano_si_distingue_dai_giochi()
    {
        var program = Exe("Altro Launcher", "altro.exe");
        var manual = new ManualLibrary(Path.Combine(_root, "launcher.json"), LauncherApps.Prefix);
        var id = manual.Add(program, "Altro")!;
        Assert.StartsWith("launcher:", id);
        var app = Assert.Single(LauncherApps.From(manual.Scan()));
        Assert.Equal((id, "Altro", program, Path.GetDirectoryName(program)), (app.Id, app.Name, app.Open, app.Folder));
    }
}
