using SuperExp.Core.Steam;

namespace SuperExp.Core.Tests;

public sealed class SteamLibraryTests : IDisposable
{
    private readonly string _root = Directory.CreateTempSubdirectory("superexp").FullName;
    public void Dispose() => Directory.Delete(_root, true);

    private void Libraries(params string[] paths)
    {
        Directory.CreateDirectory(Path.Combine(_root, "steamapps"));
        var body = string.Join("\n", paths.Select((p, i) => $"\"{i}\" {{ \"path\" \"{p.Replace("\\", "\\\\")}\" }}"));
        File.WriteAllText(Path.Combine(_root, "steamapps", "libraryfolders.vdf"), $"\"libraryfolders\" {{ {body} }}");
    }

    private static void Manifest(string library, string id, string name, string dir, int flags = 4, string extra = "")
    {
        var apps = Path.Combine(library, "steamapps");
        Directory.CreateDirectory(apps);
        File.WriteAllText(Path.Combine(apps, $"appmanifest_{id}.acf"),
            $"\"AppState\" {{ \"appid\" \"{id}\" \"name\" \"{name}\" \"installdir\" \"{dir}\" \"StateFlags\" \"{flags}\" {extra} }}");
    }

    [Fact]
    public void Trova_i_giochi_in_tutte_le_librerie_in_ordine_alfabetico()
    {
        var second = Path.Combine(_root, "disco2");
        Libraries(_root, second);
        Manifest(_root, "20", "Zeta", "Zeta", extra: "\"LastPlayed\" \"1700000000\"");
        Manifest(second, "10", "Alfa", "Alfa");
        var games = SteamLibrary.Scan(_root);
        Assert.Equal(["steam:10", "steam:20"], games.Select(g => g.Id));
        Assert.Equal(Path.Combine(second, "steamapps", "common", "Alfa"), games[0].InstallPath);
        Assert.Null(games[0].LastPlayedAt);
        Assert.Equal(DateTimeOffset.FromUnixTimeSeconds(1700000000), games[1].LastPlayedAt);
    }

    [Fact]
    public void Ignora_componenti_di_Steam_e_giochi_non_installati()
    {
        Libraries(_root);
        Manifest(_root, "228980", "Steamworks Common Redistributables", "Steamworks Shared");
        Manifest(_root, "30", "In scaricamento", "Dl", flags: 1026);
        Manifest(_root, "31", "Da aggiornare", "Upd", flags: 6);
        Assert.Equal(["steam:31"], SteamLibrary.Scan(_root).Select(g => g.Id));
    }

    [Fact]
    public void Un_disco_scollegato_o_un_file_rovinato_non_nasconde_gli_altri()
    {
        Libraries(_root, Path.Combine(_root, "scollegato"));
        Manifest(_root, "1", "Buono", "Buono");
        File.WriteAllText(Path.Combine(_root, "steamapps", "appmanifest_2.acf"), "\"AppState\" {");
        Assert.Equal(["steam:1"], SteamLibrary.Scan(_root).Select(g => g.Id));
    }

    [Theory]
    [InlineData("../../Windows")]
    [InlineData("..")]
    [InlineData("")]
    public void Rifiuta_cartelle_fuori_dalla_libreria(string dir)
    {
        Libraries(_root);
        Manifest(_root, "5", "Strano", dir);
        Assert.Empty(SteamLibrary.Scan(_root));
    }

    [Fact]
    public void Senza_elenco_librerie_usa_la_cartella_di_Steam()
    {
        Manifest(_root, "1", "Solo", "Solo");
        Assert.Single(SteamLibrary.Scan(_root));
    }
}
