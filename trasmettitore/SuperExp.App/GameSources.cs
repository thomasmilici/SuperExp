using Microsoft.Win32;
using SuperExp.Core;
using SuperExp.Core.Sessions;
using SuperExp.Core.Steam;
using SuperExp.Core.Xbox;
using SuperExp.Servizio;

namespace SuperExp.App;

/// <summary>Giochi installati su questo PC. Dalla rete arriva solo un identificativo, che si cerca qui.</summary>
internal sealed class GameSources(Catalog catalog)
{
    private readonly PlayHistory _history = new(Path.Combine(AppFolders.Data, "partite.json"));
    private readonly HttpClient _web = new() { Timeout = TimeSpan.FromSeconds(30) };
    private readonly SemaphoreSlim _one = new(1, 1);
    private GameDataCache? _data;
    private ImageStore? _images;
    private volatile IReadOnlyDictionary<string, BridgeTarget> _targets = new Dictionary<string, BridgeTarget>();

    public BridgeTarget? Find(string id) => _targets.GetValueOrDefault(id);

    public void Played(string id) => _history.Played(id, DateTimeOffset.UtcNow);

    /// <summary>
    /// Pubblica subito i giochi con quello che c'è sul PC, poi cerca in rete schede e immagini mancanti,
    /// senza affollare i negozi di richieste.
    /// </summary>
    public async Task RefreshAsync(CancellationToken cancel)
    {
        if (!await _one.WaitAsync(0, cancel)) return;
        try
        {
            _data ??= new GameDataCache(Path.Combine(AppFolders.Data, "dati-giochi.json"));
            _images ??= new ImageStore(Path.Combine(AppFolders.Data, "immagini"), _web);
            var sources = await Task.Run(Publish, cancel);
            foreach (var (id, fetch) in sources)
            {
                var asked = await _data.RefreshAsync(id, fetch, cancel);
                var cover = await _images.DownloadAsync(_data.Get(id)?.CoverUrl, cancel);
                var hero = await _images.DownloadAsync(_data.Get(id)?.HeroUrl, cancel);
                if (asked || cover || hero) await Task.Run(Publish, cancel);
                if (asked) await Task.Delay(1500, cancel);
            }
            _images.KeepOnly(sources.Keys.SelectMany(id => new[] { _data.Get(id)?.CoverUrl, _data.Get(id)?.HeroUrl }));
        }
        finally { _one.Release(); }
    }

    /// <returns>Per ogni gioco, come chiederne i dati al suo negozio.</returns>
    private Dictionary<string, Func<CancellationToken, Task<GameData?>>> Publish()
    {
        var entries = new List<CatalogEntry>();
        var targets = new Dictionary<string, BridgeTarget>();
        var sources = new Dictionary<string, Func<CancellationToken, Task<GameData?>>>();
        var root = SteamRoot();
        foreach (var game in root is null ? [] : SteamLibrary.Scan(root))
        {
            var art = Best(game.Id, SteamArtwork.Find(root!, game.AppId));
            targets[game.Id] = BridgeTarget.From(game, art);
            entries.Add(new CatalogEntry(game.Id, game.Title, _history.LastPlayed(game.Id, game.LastPlayedAt), art, _data!.Get(game.Id)?.Info));
            sources[game.Id] = cancel => AskSteam(game.AppId, cancel);
        }
        foreach (var game in XboxLibrary.Scan())
        {
            var art = Best(game.Id, new GameArtwork(null, null, null));
            targets[game.Id] = BridgeTarget.From(game, art);
            entries.Add(new CatalogEntry(game.Id, game.Title, _history.LastPlayed(game.Id, null), art, _data!.Get(game.Id)?.Info));
            sources[game.Id] = cancel => new MicrosoftStore(_web).GetAsync(game.PackageFamily, cancel);
        }
        _targets = targets;
        catalog.Replace(entries.OrderBy(e => e.Title, StringComparer.CurrentCultureIgnoreCase));
        return sources;
    }

    // Le immagini del negozio sono più grandi di quelle che Steam tiene sul PC, che restano la riserva.
    private GameArtwork Best(string id, GameArtwork local)
    {
        var data = _data!.Get(id);
        return local with { Cover = _images!.Find(data?.CoverUrl) ?? local.Cover, Hero = _images.Find(data?.HeroUrl) ?? local.Hero };
    }

    private async Task<GameData?> AskSteam(uint appId, CancellationToken cancel)
    {
        var info = await new SteamStore(_web).GetAsync(appId, cancel);
        var (cover, hero) = await new SteamAssets(_web).GetAsync(appId, cancel);
        return new GameData(info, cover, hero);
    }

    private static string? SteamRoot() =>
        Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) is string path && Directory.Exists(path) ? Path.GetFullPath(path) : null;
}
