using System.Security.Cryptography;
using System.Text;
using SuperExp.Core;
using SuperExp.Core.Steam;
using SuperExp.Core.Stores;
using SuperExp.Servizio;

namespace SuperExp.App;

/// <summary>I giochi che si possono installare: quelli di Game Pass e, se chi gioca dà la sua chiave, quelli che possiede su Steam.</summary>
internal sealed class StoreSources(Catalog catalog)
{
    private const string Steam = "steam", Xbox = "xbox";

    private readonly HttpClient _web = new() { Timeout = TimeSpan.FromSeconds(30) };
    private readonly SemaphoreSlim _one = new(1, 1);
    private readonly StoreShelf _shelf = new(Path.Combine(AppFolders.Data, "negozi.json"));
    private readonly ImageStore _images = new(Path.Combine(AppFolders.Data, "catalogo"), new HttpClient { Timeout = TimeSpan.FromSeconds(15) });
    private readonly string _keyFile = Path.Combine(AppFolders.Data, "steam.chiave");

    public bool SteamConnected => File.Exists(_keyFile);
    public int SteamGames => catalog.Store.Games.Count(g => g.Launcher == "launcher:" + Steam);

    /// <summary>Chiede ai negozi gli elenchi scaduti. Quelli dei launcher che non ci sono non servono.</summary>
    public async Task RefreshAsync(CancellationToken cancel)
    {
        await _one.WaitAsync(cancel);
        try
        {
            Publish();
            if (Has(Steam) && Key() is { } key && Account() is { } account
                && await _shelf.RefreshAsync(Steam, c => new SteamOwned(_web).GetAsync(key, account, c), cancel)) Publish();
            if (Has(Xbox) && await _shelf.RefreshAsync(Xbox, new GamePassCatalog(_web).GetAsync, cancel)) Publish();
        }
        finally { _one.Release(); }
    }

    /// <summary>Prova la chiave di chi gioca e la tiene solo se funziona, cifrata per il suo utente di Windows.</summary>
    /// <returns>Il motivo, da mostrare, se non si può.</returns>
    public async Task<string?> ConnectSteamAsync(string text, CancellationToken cancel)
    {
        if (SteamOwned.Key(text) is not { } key) return "Non sembra una chiave di Steam: sono 32 tra numeri e lettere dalla A alla F.";
        if (Account() is not { } account) return "Apri Steam su questo PC, entra con il tuo account e riprova.";
        if (await new SteamOwned(_web).GetAsync(key, account, cancel) is not { } games) return "Steam non ha accettato la chiave. Controlla di averla creata con lo stesso account che usi su questo PC.";
        await _one.WaitAsync(cancel);
        try
        {
            File.WriteAllBytes(_keyFile, ProtectedData.Protect(Encoding.ASCII.GetBytes(key), null, DataProtectionScope.CurrentUser));
            _shelf.Forget(Steam);
            await _shelf.RefreshAsync(Steam, _ => Task.FromResult<IReadOnlyList<StoreGame>?>(games), cancel);
            Publish();
        }
        finally { _one.Release(); }
        return null;
    }

    public async Task DisconnectSteamAsync(CancellationToken cancel)
    {
        await _one.WaitAsync(cancel);
        try
        {
            File.Delete(_keyFile);
            _shelf.Forget(Steam);
            Publish();
        }
        finally { _one.Release(); }
    }

    /// <summary>La locandina di un gioco, scaricata la prima volta che qualcuno la guarda.</summary>
    public async Task<string?> ArtworkAsync(StoreGame game, CancellationToken cancel)
    {
        var url = game.CoverUrl ?? (game.Id.Split(':') is [_, Steam, var id] && uint.TryParse(id, out var appId) ? (await new SteamAssets(_web).GetAsync(appId, cancel)).Cover : null);
        await _images.DownloadAsync(url, cancel);
        return _images.Find(url);
    }

    private void Publish() => catalog.ReplaceStore(_shelf.Games.Where(g => catalog.Launchers.Any(l => l.Id == g.Launcher)).OrderBy(g => g.Title, StringComparer.CurrentCultureIgnoreCase));

    private bool Has(string launcher) => catalog.Launchers.Any(l => l.Id == "launcher:" + launcher);

    private string? Key()
    {
        try { return File.Exists(_keyFile) ? SteamOwned.Key(Encoding.ASCII.GetString(ProtectedData.Unprotect(File.ReadAllBytes(_keyFile), null, DataProtectionScope.CurrentUser))) : null; }
        catch (Exception e) when (e is CryptographicException or IOException or UnauthorizedAccessException)
        {
            Log.Write("La chiave di Steam non si legge più: va inserita di nuovo.");
            return null;
        }
    }

    private static ulong? Account()
    {
        try { return GameSources.SteamRoot() is { } root ? SteamOwned.Account(File.ReadAllText(Path.Combine(root, "config", "loginusers.vdf"))) : null; }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return null; }
    }
}
