using System.Text.Json;
using SuperExp.Core.Epic;

namespace SuperExp.Core.Tests;

public sealed class EpicLibraryTests : IDisposable
{
    private readonly string _root = Directory.CreateTempSubdirectory("superexp").FullName;
    public void Dispose() => Directory.Delete(_root, true);

    private void Item(string name, object? changes = null, bool installed = true)
    {
        var folder = Path.Combine(_root, "giochi", name);
        if (installed) Directory.CreateDirectory(folder);
        var fields = new Dictionary<string, object?>
        {
            ["AppName"] = name, ["DisplayName"] = $"Gioco {name}", ["CatalogNamespace"] = "fn", ["CatalogItemId"] = "4fe75bbc",
            ["AppCategories"] = new[] { "games", "applications" }, ["bIsIncompleteInstall"] = false, ["InstallLocation"] = folder,
        };
        foreach (var p in changes?.GetType().GetProperties() ?? []) fields[p.Name] = p.GetValue(changes);
        File.WriteAllText(Path.Combine(_root, $"{name}.item"), JsonSerializer.Serialize(fields));
    }

    [Fact]
    public void Riconosce_un_gioco_installato_da_Epic()
    {
        Item("Isola");
        var game = Assert.Single(EpicLibrary.Scan(_root));
        Assert.Equal("epic:Isola", game.Id);
        Assert.Equal("Gioco Isola", game.Title);
        Assert.Equal(Path.Combine(_root, "giochi", "Isola"), game.InstallPath);
        Assert.Equal("com.epicgames.launcher://apps/fn%3A4fe75bbc%3AIsola?action=launch&silent=true", game.LaunchUri);
        Assert.Equal(("fn", "4fe75bbc"), (game.Namespace, game.ItemId));
    }

    [Fact]
    public void Ignora_aggiunte_strumenti_e_installazioni_a_meta()
    {
        Item("Buono");
        Item("Aggiunta", new { AppCategories = new[] { "addons", "applications" } });
        Item("AggiuntaAutonoma", new { AppCategories = new[] { "addons", "addons/launchable", "games" } });
        Item("Plugin", new { AppCategories = new[] { "plugins", "plugins/engine" } });
        Item("UE_5", new { AppCategories = new[] { "engines", "applications" } });
        Item("Meta", new { bIsIncompleteInstall = true });
        Item("Assente", installed: false);
        Assert.Equal(["epic:AggiuntaAutonoma", "epic:Buono"], EpicLibrary.Scan(_root).Select(g => g.Id).Order(StringComparer.Ordinal));
    }

    [Theory]
    [InlineData("gioco?action=uninstall")]
    [InlineData("gioco%3Aaltro")]
    [InlineData("gioco altro")]
    [InlineData("")]
    public void Rifiuta_nomi_che_cambierebbero_il_comando(string app)
    {
        Item("Strano", new { AppName = app });
        Assert.Empty(EpicLibrary.Scan(_root));
    }

    [Fact]
    public void Un_file_rovinato_o_la_cartella_assente_non_bloccano()
    {
        Item("Buono");
        File.WriteAllText(Path.Combine(_root, "rotto.item"), "{");
        File.WriteAllText(Path.Combine(_root, "elenco.item"), "[]");
        Assert.Single(EpicLibrary.Scan(_root));
        Assert.Empty(EpicLibrary.Scan(Path.Combine(_root, "assente")));
    }

    [Fact]
    public void Un_intero_disco_non_e_la_cartella_di_un_gioco()
    {
        Item("Disco", new { InstallLocation = Path.GetPathRoot(_root) });
        Assert.Empty(EpicLibrary.Scan(_root));
    }
}
