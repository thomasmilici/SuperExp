using System.Xml.Linq;
using SuperExp.Core.Apollo;

namespace SuperExp.Core.Tests;

public class HelperTaskTests
{
    private static string Define(string file = @"C:\Program Files\Apollo & C\sunshine.conf") => HelperTask.Definition(@"C:\Program Files\SuperExp\x.ps1", file, "ApolloService");

    private static string Value(string name) => XDocument.Parse(Define()).Descendants().Single(e => e.Name.LocalName == name).Value;

    [Fact]
    public void Usa_solo_file_e_servizio_fissati_alla_preparazione() =>
        Assert.EndsWith(@"-File ""C:\Program Files\SuperExp\x.ps1"" -Impostazioni ""C:\Program Files\Apollo & C\sunshine.conf"" -Servizio ""ApolloService""", Value("Arguments"));

    [Fact]
    public void Chi_e_al_PC_la_avvia_ma_non_la_cambia()
    {
        Assert.Equal("S-1-5-18", Value("UserId"));
        Assert.Contains("(A;;GRGX;;;IU)", Value("SecurityDescriptor"));
    }

    [Fact]
    public void Un_percorso_che_chiude_le_virgolette_non_passa() => Assert.Throws<ArgumentException>(() => Define("a\" -Command b"));
}
