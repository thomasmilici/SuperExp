using System.Collections.Concurrent;
using System.Diagnostics;
using Microsoft.Win32;
using SuperExp.Core;
using SuperExp.Core.Ea;
using SuperExp.Core.Epic;
using SuperExp.Core.Launchers;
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
    private readonly ManualLibrary _manual = new(Path.Combine(AppFolders.Data, "manuali.json"));
    private readonly ManualLibrary _manualLaunchers = new(Path.Combine(AppFolders.Data, "launcher.json"), LauncherApps.Prefix);
    private readonly ConcurrentQueue<string> _renamed = new();
    private GameDataCache? _data;
    private ImageStore? _images;
    private volatile HashSet<string> _folders = [];
    private volatile bool _wanted;
    private volatile IReadOnlyDictionary<string, BridgeTarget> _targets = new Dictionary<string, BridgeTarget>();

    private volatile IReadOnlyList<LauncherApp> _launchers = [];

    /// <param name="page">Con un launcher, il gioco di cui aprire la pagina.</param>
    public BridgeTarget? Find(string id, string? page = null) =>
        _targets.GetValueOrDefault(id) ?? (_launchers.FirstOrDefault(l => l.Id == id) is { } app ? BridgeTarget.From(app, page is null ? null : LauncherApps.Page(page)) : null);

    /// <summary>Il gioco a cui appartiene un processo.</summary>
    public BridgeTarget? Of(uint pid) => pid == 0 ? null : _targets.Values.FirstOrDefault(t => t.Owns(pid));

    /// <summary>Un gioco aperto adesso, chiunque l'abbia avviato.</summary>
    public BridgeTarget? Open() => _targets.Values.FirstOrDefault(t => GameProbe.Sample(t.Owns).GameRunning);

    /// <summary>Aggiunge un launcher che SuperExp non conosce, scelto su questo PC.</summary>
    /// <returns>Il motivo, da mostrare, se non si può.</returns>
    public string? AddLauncher(string program)
    {
        if (PathRules.IsInside(program, Environment.GetFolderPath(Environment.SpecialFolder.Windows))) return "Questo programma fa parte di Windows: scegli quello del launcher.";
        if (_launchers.Any(l => l.Owns(program))) return "Questo launcher è già nell’elenco.";
        return _manualLaunchers.Add(program, Title(program) ?? "Launcher") is null ? "Scegli il programma del launcher, dentro la sua cartella." : null;
    }

    /// <summary>Aggiunge un programma scelto su questo PC. Il titolo è quello che il programma dichiara, e si può cambiare.</summary>
    /// <returns>Il motivo, da mostrare, se non si può.</returns>
    public string? AddManual(string program)
    {
        // Chiudere un gioco che sta nella cartella di Windows vorrebbe dire chiudere Windows.
        if (PathRules.IsInside(program, Environment.GetFolderPath(Environment.SpecialFolder.Windows))) return "Questo programma fa parte di Windows: scegli quello del gioco.";
        if (_folders.Any(f => PathRules.IsInside(program, f))) return "Questo gioco è già nell’elenco.";
        return _manual.Add(program, Title(program) ?? "Gioco") is null ? "Scegli il programma del gioco, dentro la sua cartella." : null;
    }

    /// <summary>Aggiunto a mano, quindi si può rinominare e togliere.</summary>
    public bool IsManual(string launcher) => _manualLaunchers.Has(launcher);

    private static string? Title(string program)
    {
        var about = FileVersionInfo.GetVersionInfo(program);
        return new[] { about.ProductName, about.FileDescription, Path.GetFileName(Path.GetDirectoryName(program)) }.FirstOrDefault(t => !string.IsNullOrWhiteSpace(t));
    }

    public void RenameManual(string id, string title)
    {
        _manualLaunchers.Rename(id, title);
        // Scheda e locandina possono essere di un altro gioco: si cercano di nuovo.
        if (_manual.Rename(id, title)) _renamed.Enqueue(id);
    }

    public void RemoveManual(string id)
    {
        if (!_manual.Remove(id)) _manualLaunchers.Remove(id);
    }

    public void Played(string id) => _history.Played(id, DateTimeOffset.UtcNow);

    /// <summary>
    /// Pubblica subito i giochi con quello che c'è sul PC, poi cerca in rete schede e immagini mancanti,
    /// senza affollare i negozi di richieste.
    /// </summary>
    public async Task RefreshAsync(CancellationToken cancel)
    {
        _wanted = true;
        if (!await _one.WaitAsync(0, cancel)) return;
        try
        {
            _data ??= new GameDataCache(Path.Combine(AppFolders.Data, "giochi.json"));
            _images ??= new ImageStore(Path.Combine(AppFolders.Data, "immagini"), _web);
            while (_wanted)
            {
                _wanted = false;
                await RefreshOnceAsync(_data, _images, cancel);
            }
        }
        finally { _one.Release(); }
    }

    private async Task RefreshOnceAsync(GameDataCache data, ImageStore images, CancellationToken cancel)
    {
        while (_renamed.TryDequeue(out var renamed)) data.Forget(renamed);
        var sources = await Task.Run(Publish, cancel);
        foreach (var (id, fetch) in sources)
        {
            if (_wanted) return; // l'elenco è cambiato: si riparte da quello nuovo
            var asked = await data.RefreshAsync(id, fetch, cancel);
            var arrived = false;
            foreach (var url in Images(id)) arrived |= await images.DownloadAsync(url, cancel);
            if (asked || arrived) await Task.Run(Publish, cancel);
            if (asked) await Task.Delay(1500, cancel);
        }
        images.KeepOnly(sources.Keys.SelectMany(Images));
    }

    /// <returns>Per ogni gioco, come chiederne i dati al suo negozio.</returns>
    private Dictionary<string, Func<CancellationToken, Task<GameData?>>> Publish()
    {
        var entries = new List<CatalogEntry>();
        var targets = new Dictionary<string, BridgeTarget>();
        var sources = new Dictionary<string, Func<CancellationToken, Task<GameData?>>>();
        // Alcuni giochi si installano da un launcher e ne aprono un altro, e compaiono in tutti e due: vale quello da cui vengono.
        var folders = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var programs = LauncherFolders.Programs();
        IReadOnlyList<LauncherApp> launchers =
            [.. LauncherApps.Find(LauncherFolders.Handler, programs), .. XboxLibrary.HasApp ? [LauncherApps.Xbox] : Array.Empty<LauncherApp>(), .. LauncherApps.From(_manualLaunchers.Scan())];
        var root = SteamRoot();
        foreach (var game in root is null ? [] : SteamLibrary.Scan(root))
        {
            folders.Add(game.InstallPath);
            Add(game.Id, game.Title, game.LastPlayedAt, SteamArtwork.Find(root!, game.AppId), art => BridgeTarget.From(game, art), cancel => AskSteam(game.AppId, cancel));
        }
        foreach (var game in XboxLibrary.Scan())
            Add(game.Id, game.Title, null, NoArtwork, art => BridgeTarget.From(game, art), cancel => AskMicrosoft(game.PackageFamily, cancel));
        // Con il launcher nuovo il vecchio elenco sparisce, a volte mentre si gioca: si leggono sempre tutti e due.
        foreach (var game in EpicInstallations.Scan(LauncherFolders.EpicInstallations).Concat(EpicLibrary.Scan(LauncherFolders.EpicManifests)).DistinctBy(g => g.Id))
            if (folders.Add(game.InstallPath))
                Add(game.Id, game.Title, null, NoArtwork, art => BridgeTarget.From(game, art), cancel => AskEpic(game, cancel));
        foreach (var game in (IEnumerable<LauncherGame>)[.. EaLibrary.Scan(programs), .. UbisoftLibrary.Scan(LauncherFolders.Ubisoft(), programs),
                     .. GogLibrary.Scan(programs), .. ProgramLibrary.Scan(programs), .. _manual.Scan()])
            if (folders.Add(game.InstallPath))
                Add(game.Id, game.Title, null, game.Artwork ?? NoArtwork, art => BridgeTarget.From(game, art), cancel => AskByTitle(game.Title, cancel));
        _targets = targets;
        _launchers = launchers;
        catalog.Launchers = [.. launchers.OrderBy(l => l.Name, StringComparer.CurrentCultureIgnoreCase).Select(l => new LauncherCard(l.Id, l.Name, l.UsesPad))];
        _folders = folders;
        catalog.Replace(entries.OrderBy(e => e.Title, StringComparer.CurrentCultureIgnoreCase));
        return sources;

        void Add(string id, string title, DateTimeOffset? played, GameArtwork local, Func<GameArtwork, BridgeTarget> target, Func<CancellationToken, Task<GameData?>> ask)
        {
            var art = Best(id, local);
            targets[id] = target(art);
            entries.Add(new CatalogEntry(id, title, _history.LastPlayed(id, played), art, _data!.Get(id)?.Info,
                launchers.FirstOrDefault(l => l.Id == LauncherApps.Of(id))?.Id, Removable: id.StartsWith("xbox:", StringComparison.Ordinal)));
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

    // Questi launcher non hanno un catalogo da interrogare senza accesso.
    private async Task<GameData?> AskByTitle(string title, CancellationToken cancel) =>
        await AskSteam(title, cancel) ?? await new MicrosoftStore(_web).FindAsync(title, cancel);

    /// <summary>Lo stesso gioco su Steam, se c'è. Gli altri negozi non hanno il voto di Metacritic.</summary>
    private async Task<GameData?> AskSteam(string title, CancellationToken cancel) =>
        await new SteamStore(_web).FindAsync(title, cancel) is { } appId ? await AskSteam(appId, cancel) : null;

    private async Task<GameData?> AskMicrosoft(string family, CancellationToken cancel)
    {
        var data = await new MicrosoftStore(_web).GetAsync(family, cancel);
        return data?.StoreTitle is { } title ? Complete(data, await AskSteam(title, cancel)) : data;
    }

    private async Task<GameData?> AskEpic(EpicGame game, CancellationToken cancel) =>
        Complete(await new EpicStore(_web, LauncherFolders.EpicCatalogs).GetAsync(game.Namespace, game.ItemId, cancel), await AskSteam(game.Title, cancel));

    // Qualche locandina è solo un logo: se lo stesso gioco è anche su Steam, quella di Steam fa da riserva.
    private static GameData? Complete(GameData? data, GameData? steam) =>
        data is null || steam is null ? data ?? steam
            : data with { SpareCoverUrl = steam.CoverUrl, Info = data.Info is { } info ? info with { Metacritic = steam.Info?.Metacritic } : steam.Info };

    internal static string? SteamRoot() =>
        Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) is string path && Directory.Exists(path) ? Path.GetFullPath(path) : null;
}
