namespace SuperExp.Core.Steam;

/// <summary>File immagine già presenti sul PC. I percorsi restano sul PC: al ricevitore vanno solo le immagini.</summary>
public sealed record GameArtwork(string? Cover, string? Hero);

public static class SteamArtwork
{
    public static GameArtwork Find(string steamRoot, uint appId)
    {
        var cache = Path.Combine(steamRoot, "appcache", "librarycache");
        return new GameArtwork(Find(cache, appId, "library_600x900.jpg"), Find(cache, appId, "library_hero.jpg"));
    }

    // Steam ha cambiato più volte la disposizione: cartella del gioco, sottocartella, oppure un unico elenco di file.
    private static string? Find(string cache, uint appId, string name)
    {
        var folder = Path.Combine(cache, appId.ToString());
        try
        {
            if (Directory.Exists(folder)
                && Directory.EnumerateFiles(folder, name, SearchOption.AllDirectories).FirstOrDefault() is { } found)
                return found;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        var old = Path.Combine(cache, $"{appId}_{name}");
        return File.Exists(old) ? old : null;
    }
}
