using System.Text.Json;
using SuperExp.Core.Epic;

namespace SuperExp.Core.Tests;

/// <summary>Il launcher di Epic riscritto nel 2026: un registro in cui ogni riga aggiorna le precedenti, senza titoli.</summary>
public sealed class EpicInstallationsTests : IDisposable
{
    private readonly string _data = Directory.CreateTempSubdirectory("superexp").FullName;
    private readonly List<string> _lines = ["""{"version":1,"writtenAt":"2027-01-01T14:48:05Z","entries":4}"""];
    public void Dispose() => Directory.Delete(_data, true);

    private string File_ => Path.Combine(_data, "installations.jsonl");

    private void Line(string name, object? changes = null, bool installed = true)
    {
        var folder = Path.Combine(_data, "giochi", name);
        if (installed) Directory.CreateDirectory(folder);
        var fields = new Dictionary<string, object?>
        {
            ["installationId"] = $"ID-{name}", ["complete"] = true, ["dir"] = folder, ["platform"] = "Windows", ["namespace"] = "fn",
            ["itemId"] = $"voce-{name}", ["artifactId"] = name, ["version"] = "1.0", ["launchExecutable"] = "gioco.exe",
        };
        foreach (var p in changes?.GetType().GetProperties() ?? [])
            if (p.GetValue(changes) is { } value) fields[p.Name] = value;
            else fields.Remove(p.Name);
        _lines.Add(JsonSerializer.Serialize(fields));
        File.WriteAllText(File_, string.Join('\n', _lines) + '\n');
    }

    private void Catalog(params (string Name, string Title, string[] Categories)[] items) => Write("cache/prod/catalog-cache.json", new
    {
        schemaVersion = 1,
        items = items.ToDictionary(i => $"voce-{i.Name}", i => new { item = new { id = $"voce-{i.Name}", title = i.Title, categories = i.Categories.Select(c => new { path = c }) } }),
    });

    private void Write(string file, object content)
    {
        var path = Path.Combine(_data, file);
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        File.WriteAllText(path, JsonSerializer.Serialize(content));
    }

    private IEnumerable<string> Ids() => EpicInstallations.Scan(_data).Select(g => g.Id).Order(StringComparer.Ordinal);

    [Fact]
    public void Riconosce_un_gioco_con_lo_stesso_identificativo_di_prima()
    {
        Line("Isola");
        Catalog(("Isola", "L’isola", ["games", "applications"]));
        var game = Assert.Single(EpicInstallations.Scan(_data));
        Assert.Equal("epic:Isola", game.Id);
        Assert.Equal("L’isola", game.Title);
        Assert.Equal(Path.Combine(_data, "giochi", "Isola"), game.InstallPath);
        Assert.Equal("com.epicgames.launcher://apps/fn%3Avoce-Isola%3AIsola?action=launch&silent=true", game.Open);
    }

    [Fact]
    public void Un_gioco_che_si_aggiorna_resta_in_elenco()
    {
        Line("Isola");
        Line("Isola", new { complete = false, pendingVersion = "1.1" });
        Assert.Equal(["epic:Isola"], Ids());
    }

    [Fact]
    public void Un_gioco_ancora_da_scaricare_non_c_e()
    {
        Line("Nuovo", new { complete = false, version = (string?)null, pendingVersion = "1.0" });
        Assert.Empty(Ids());
        Line("Nuovo");
        Assert.Equal(["epic:Nuovo"], Ids());
    }

    [Fact]
    public void Vale_l_ultima_riga_di_ogni_installazione()
    {
        Line("Tolto");
        Line("Buono");
        Line("Tolto", new { deleted = true });
        Line("Assente", installed: false);
        Assert.Equal(["epic:Buono"], Ids());
    }

    [Fact]
    public void Ignora_aggiunte_e_strumenti()
    {
        Line("Buono");
        Line("Aggiunta", new { parentInstallationId = "ID-Buono" });
        Line("Motore");
        Line("Programma");
        Catalog(("Buono", "Buono", ["games"]), ("Motore", "Motore", ["engines", "engines/ue5"]), ("Programma", "Programma", ["software", "applications"]));
        Assert.Equal(["epic:Buono"], Ids());
    }

    [Fact]
    public void Il_motore_di_Unreal_non_e_un_gioco_nemmeno_senza_catalogo()
    {
        Line("UE_5.6");
        Assert.Empty(Ids());
    }

    [Fact]
    public void Se_il_catalogo_e_scaduto_il_titolo_viene_dal_vecchio_file_o_dalla_cartella()
    {
        Line("Vecchio");
        Line("Solo");
        Write("import-scan/v1-items/ID-Vecchio.item", new { DisplayName = "Il vecchio gioco", AppCategories = new[] { "games" } });
        Assert.Equal(["Il vecchio gioco", "Solo"], EpicInstallations.Scan(_data).Select(g => g.Title).Order(StringComparer.Ordinal));
    }

    [Fact]
    public void Una_riga_scritta_a_meta_non_cancella_le_altre()
    {
        Line("Buono");
        File.AppendAllText(File_, """{"installationId":"ID-Buono","comp""");
        Assert.Equal(["epic:Buono"], Ids());
    }

    [Fact]
    public void Mentre_il_launcher_riscrive_il_file_vale_la_copia_di_prima()
    {
        Line("Buono");
        File.Move(File_, File_ + ".prev");
        Assert.Equal(["epic:Buono"], Ids());
    }

    [Fact]
    public void Si_legge_anche_mentre_il_launcher_lo_tiene_aperto()
    {
        Line("Buono");
        using var held = new FileStream(File_, FileMode.Open, FileAccess.ReadWrite, FileShare.ReadWrite);
        Assert.Equal(["epic:Buono"], Ids());
    }

    [Fact]
    public void Senza_il_nuovo_launcher_non_c_e_niente() => Assert.Empty(EpicInstallations.Scan(Path.Combine(_data, "assente")));

    [Theory]
    [InlineData("gioco?action=uninstall")]
    [InlineData("gioco%3Aaltro")]
    public void Rifiuta_nomi_che_cambierebbero_il_comando(string app)
    {
        Line("Strano", new { artifactId = app });
        Assert.Empty(Ids());
    }

    [Theory]
    [InlineData("../ID-Vecchio")]
    [InlineData("..")]
    public void L_identificativo_di_un_installazione_non_porta_fuori_dalla_cartella(string id)
    {
        Write("import-scan/ID-Vecchio.item", new { DisplayName = "Fuori" });
        Line("Solo", new { installationId = id });
        Assert.DoesNotContain(EpicInstallations.Scan(_data), g => g.Title == "Fuori");
    }
}
