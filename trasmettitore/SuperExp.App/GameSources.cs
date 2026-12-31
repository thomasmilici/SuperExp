using Microsoft.Win32;
using SuperExp.Core.Sessions;
using SuperExp.Core.Steam;
using SuperExp.Servizio;

namespace SuperExp.App;

/// <summary>Giochi installati su questo PC. Dalla rete arriva solo un identificativo, che si cerca qui.</summary>
internal sealed class GameSources(Catalog catalog)
{
    private readonly PlayHistory _history = new(Path.Combine(AppFolders.Data, "partite.json"));
    private readonly HttpClient _web = new() { Timeout = TimeSpan.FromSeconds(10) };
    private readonly SemaphoreSlim _one = new(1, 1);
    private SteamInfoCache? _info;
    private volatile IReadOnlyDictionary<string, BridgeTarget> _targets = new Dictionary<string, BridgeTarget>();

    public BridgeTarget? Find(string id) => _targets.GetValueOrDefault(id);

    public void Played(string id) => _history.Played(id, DateTimeOffset.UtcNow);

    /// <summary>Pubblica subito i giochi, poi completa le schede che mancano senza affollare Steam di richieste.</summary>
    public async Task RefreshAsync(CancellationToken cancel)
    {
        if (!await _one.WaitAsync(0, cancel)) return;
        try
        {
            _info ??= new SteamInfoCache(Path.Combine(AppFolders.Data, "schede.json"), new SteamStore(_web).GetAsync);
            var steam = await Task.Run(Publish, cancel);
            var asked = 0;
            foreach (var game in steam)
            {
                if (!await _info.RefreshAsync(game.AppId, cancel)) continue;
                asked++;
                await Task.Delay(1500, cancel);
            }
            if (asked > 0) await Task.Run(Publish, cancel);
        }
        finally { _one.Release(); }
    }

    private IReadOnlyList<SteamGame> Publish()
    {
        var entries = new List<CatalogEntry>();
        var targets = new Dictionary<string, BridgeTarget>();
        var steam = SteamRoot() is { } root ? SteamLibrary.Scan(root) : [];
        foreach (var game in steam)
        {
            var art = SteamArtwork.Find(SteamRoot()!, game.AppId);
            targets[game.Id] = BridgeTarget.From(game, art);
            entries.Add(new CatalogEntry(game.Id, game.Title, _history.LastPlayed(game.Id, game.LastPlayedAt), art, _info!.Get(game.AppId)));
        }
        foreach (var game in XboxLibrary.Scan())
        {
            targets[game.Id] = BridgeTarget.From(game);
            entries.Add(new CatalogEntry(game.Id, game.Title, _history.LastPlayed(game.Id, null), new GameArtwork(null, null, null), null));
        }
        _targets = targets;
        catalog.Replace(entries.OrderBy(e => e.Title, StringComparer.CurrentCultureIgnoreCase));
        return steam;
    }

    private static string? SteamRoot() =>
        Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) is string path && Directory.Exists(path) ? Path.GetFullPath(path) : null;
}
