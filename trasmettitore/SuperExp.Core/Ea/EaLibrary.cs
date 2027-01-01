using System.Text.RegularExpressions;
using System.Xml;
using System.Xml.Linq;
using SuperExp.Core.Launchers;
using SuperExp.Core.Sessions;

namespace SuperExp.Core.Ea;

/// <summary>
/// Giochi dell'app EA. L'elenco dell'app è cifrato: le cartelle arrivano dai programmi installati,
/// dove il comando per disinstallare è sempre quello di EA; identificativo e titolo dal file che ogni gioco EA tiene nella propria cartella.
/// </summary>
public static partial class EaLibrary
{
    public static IReadOnlyList<LauncherGame> Scan(IEnumerable<InstalledProgram> programs)
    {
        var games = new Dictionary<string, LauncherGame>();
        foreach (var program in programs)
            if (program.Uninstall?.Contains(@"\EAInstaller\", StringComparison.OrdinalIgnoreCase) == true && PathRules.GameFolder(program.Folder) is { } path && Read(path) is { } game)
                games.TryAdd(game.Id, game);
        return [.. games.Values];
    }

    private static LauncherGame? Read(string folder)
    {
        XElement root;
        try { root = XDocument.Load(Path.Combine(folder, "__Installer", "installerdata.xml")).Root!; }
        catch (Exception e) when (e is XmlException or IOException or UnauthorizedAccessException) { return null; }

        var ids = root.Descendants("contentID").Select(i => i.Value.Trim()).ToList();
        if (ids.Count == 0 || !ids.All(i => ContentId().IsMatch(i)) || Title(root) is not { } title) return null;
        return new LauncherGame($"ea:{ids[0]}", title, folder, $"origin2://game/launch/?offerIds={string.Join(',', ids)}");
    }

    // Il titolo inglese è quello che più spesso coincide con gli altri negozi, da cui arriva la locandina.
    private static string? Title(XElement root)
    {
        var titles = root.Descendants("gameTitle").Select(t => (Language: (string?)t.Attribute("locale"), Text: t.Value.Trim()))
            .Concat(root.Descendants("localeInfo").Select(l => (Language: (string?)l.Attribute("locale"), Text: l.Element("title")?.Value.Trim() ?? "")))
            .Where(t => t.Text.Length > 0).ToList();
        return titles.OrderByDescending(t => t.Language == "en_US").FirstOrDefault().Text;
    }

    [GeneratedRegex(@"\A[A-Za-z0-9._-]+\z")]
    private static partial Regex ContentId();
}
