using System.Text.RegularExpressions;

namespace SuperExp.Core.Steam;

/// <summary>File immagine già presenti sul PC. I percorsi restano sul PC: al ricevitore vanno solo le immagini.</summary>
public sealed record GameArtwork(string? Cover, string? Hero, string? Logo);

/// <summary>
/// Steam ha cambiato più volte nomi e disposizione: file nella cartella del gioco, in una sottocartella,
/// oppure in un unico elenco con il numero del gioco davanti. Alcuni nomi finiscono con la lingua.
/// </summary>
public static partial class SteamArtwork
{
    public static GameArtwork Find(string steamRoot, uint appId)
    {
        var cache = Path.Combine(steamRoot, "appcache", "librarycache");
        var files = GameFiles(cache, appId);
        return new GameArtwork(
            Pick(files, CoverName()),
            Pick(files, HeroName()),
            Pick(files, LogoName()));
    }

    private static List<string> GameFiles(string cache, uint appId)
    {
        var folder = Path.Combine(cache, appId.ToString());
        return [.. Files(folder, "*", SearchOption.AllDirectories), .. Files(cache, $"{appId}_*", SearchOption.TopDirectoryOnly)];
    }

    private static string[] Files(string folder, string pattern, SearchOption depth)
    {
        try { return Directory.Exists(folder) ? Directory.GetFiles(folder, pattern, depth) : []; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return []; }
    }

    // Il nome più corto è quello senza lingua.
    private static string? Pick(List<string> files, Regex name) =>
        files.Where(f => name.IsMatch(Path.GetFileName(f))).OrderBy(f => Path.GetFileName(f).Length).ThenBy(f => f, StringComparer.Ordinal).FirstOrDefault();

    [GeneratedRegex(@"^(\d+_)?library_(600x900|capsule)(_(?!blur)[a-z]+)?\.jpg$", RegexOptions.IgnoreCase)]
    private static partial Regex CoverName();

    [GeneratedRegex(@"^(\d+_)?library_hero(_(?!blur)[a-z]+)?\.jpg$", RegexOptions.IgnoreCase)]
    private static partial Regex HeroName();

    [GeneratedRegex(@"^(\d+_)?logo(_[a-z]+)?\.png$", RegexOptions.IgnoreCase)]
    private static partial Regex LogoName();
}
