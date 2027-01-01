using Microsoft.Win32;
using SuperExp.Core;
using SuperExp.Core.Ea;
using SuperExp.Core.Epic;
using SuperExp.Core.Sessions;
using SuperExp.Core.Steam;
using SuperExp.Core.Xbox;
using SuperExp.Servizio;

namespace SuperExp.App;

/// <summary>Giochi installati su questo PC. Dalla rete arriva solo un identificativo, che si cerca qui.</summary>
internal sealed class GameSources(Catalog catalog)
{
    private static readonly GameArtwork NoArtwork = new(null, null, null);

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
            _data ??= new GameDataCache(Path.Combine(AppFolders.Data, "giochi.json"));
            _images ??= new ImageStore(Path.Combine(AppFolders.Data, "immagini"), _web);
            var sources = await Task.Run(Publish, cancel);
            foreach (var (id, fetch) in sources)
            {
                var asked = await _data.RefreshAsync(id, fetch, cancel);
                var arrived = false;
                foreach (var url in Images(id)) arrived |= await _images.DownloadAsync(url, cancel);
                if (asked || arrived) await Task.Run(Publish, cancel);
                if (asked) await Task.Delay(1500, cancel);
            }
            _images.KeepOnly(sources.Keys.SelectMany(Images));
        }
        finally { _one.Release(); }
    }

    /// <returns>Per ogni gioco, come chiederne i dati al suo negozio.</returns>
    private Dictionary<string, Func<CancellationToken, Task<GameData?>>> Publish()
    {
        var entries = new List<CatalogEntry>();
        var targets = new Dictionary<string, BridgeTarget>();
        var sources = new Dictionary<string, Func<CancellationToken, Task<GameData?>>>();
        // Alcuni giochi EA si installano da Steam o da Epic e compaiono anche nel registro: vale il launcher da cui vengono.
        var folders = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var root = SteamRoot();
        foreach (var game in root is null ? [] : SteamLibrary.Scan(root))
        {
            folders.Add(game.InstallPath);
            Add(game.Id, game.Title, game.LastPlayedAt, SteamArtwork.Find(root!, game.AppId), art => BridgeTarget.From(game, art), cancel => AskSteam(game.AppId, cancel));
        }
        foreach (var game in XboxLibrary.Scan())
            Add(game.Id, game.Title, null, NoArtwork, art => BridgeTarget.From(game, art), cancel => AskMicrosoft(game.PackageFamily, cancel));
        foreach (var game in EpicLibrary.Scan(LauncherFolders.EpicManifests))
            if (folders.Add(game.InstallPath))
                Add(game.Id, game.Title, null, NoArtwork, art => BridgeTarget.From(game, art), cancel => AskEpic(game, cancel));
        foreach (var game in EaLibrary.Scan(LauncherFolders.Ea()))
            if (folders.Add(game.InstallPath))
                Add(game.Id, game.Title, null, NoArtwork, art => BridgeTarget.From(game, art), cancel => AskSteam(game.Title, cancel));
        _targets = targets;
        catalog.Replace(entries.OrderBy(e => e.Title, StringComparer.CurrentCultureIgnoreCase));
        return sources;

        void Add(string id, string title, DateTimeOffset? played, GameArtwork local, Func<GameArtwork, BridgeTarget> target, Func<CancellationToken, Task<GameData?>> ask)
        {
            var art = Best(id, local);
            targets[id] = target(art);
            entries.Add(new CatalogEntry(id, title, _history.LastPlayed(id, played), art, _data!.Get(id)?.Info));
            sources[id] = ask;
        }
    }

    private IEnumerable<string?> Images(string id) => _data!.Get(id) is { } d ? [d.CoverUrl, d.SpareCoverUrl, d.HeroUrl] : [];

    // Le immagini del negozio sono più grandi di quelle che Steam tiene sul PC, che restano la riserva.
    private GameArtwork Best(string id, GameArtwork local)
    {
        var data = _data!.Get(id);
        return local with { Cover = _images!.Best(data?.CoverUrl, data?.SpareCoverUrl) ?? local.Cover, Hero = _images.Find(data?.HeroUrl) ?? local.Hero };
    }

    private async Task<GameData?> AskSteam(uint appId, CancellationToken cancel)
    {
        var info = await new SteamStore(_web).GetAsync(appId, cancel);
        var (cover, hero) = await new SteamAssets(_web).GetAsync(appId, cancel);
        return new GameData(info, cover, hero);
    }

    /// <summary>Lo stesso gioco su Steam, se c'è: l'app EA non ha un catalogo da interrogare, e gli altri negozi non hanno il voto di Metacritic.</summary>
    private async Task<GameData?> AskSteam(string title, CancellationToken cancel) =>
        await new SteamStore(_web).FindAsync(title, cancel) is { } appId ? await AskSteam(appId, cancel) : null;

    private async Task<GameData?> AskMicrosoft(string family, CancellationToken cancel)
    {
        var data = await new MicrosoftStore(_web).GetAsync(family, cancel);
        return data?.StoreTitle is { } title ? Complete(data, await AskSteam(title, cancel)) : data;
    }

    private async Task<GameData?> AskEpic(EpicGame game, CancellationToken cancel) =>
        Complete(await new EpicStore(_web, LauncherFolders.EpicCatalog).GetAsync(game.Namespace, game.ItemId, cancel), await AskSteam(game.Title, cancel));

    // Qualche locandina è solo un logo: se lo stesso gioco è anche su Steam, quella di Steam fa da riserva.
    private static GameData? Complete(GameData? data, GameData? steam) =>
        data is null || steam is null ? data ?? steam
            : data with { SpareCoverUrl = steam.CoverUrl, Info = data.Info is { } info ? info with { Metacritic = steam.Info?.Metacritic } : steam.Info };

    private static string? SteamRoot() =>
        Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) is string path && Directory.Exists(path) ? Path.GetFullPath(path) : null;
}
