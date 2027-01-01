using System.Net;
using System.Diagnostics;
using System.Reflection;
using SuperExp.Core.Apollo;
using SuperExp.Core.Updates;
using SuperExp.Servizio;

namespace SuperExp.App;

/// <summary>SuperExp in esecuzione accanto all'orologio: rete, giochi, partite e finestra.</summary>
internal sealed class Agent : ApplicationContext
{
    private readonly CancellationTokenSource _stop = new();
    private readonly NotifyIcon _tray;
    // Una finestra mai mostrata, solo per tornare nel thread dell'interfaccia.
    private readonly Control _ui = new();
    private readonly RegisteredWaitHandle _show;
    private const int Often = 60 * 1000, Seldom = 10 * 60 * 1000;
    private static readonly TimeSpan LongestDownload = TimeSpan.FromHours(3);

    private readonly System.Windows.Forms.Timer _rescan = new() { Interval = Seldom };
    private DateTimeOffset _launcherAt;
    private MainWindow? _window;
    private Host? _host;
    private Discovery? _discovery;
    private GameSources? _games;
    private StoreSources? _stores;
    private BridgeServer? _bridge;
    private Cover? _cover;
    private CancellationTokenSource? _watching;
    private readonly ApolloWeb _apollo = ApolloDoor.Open();
    private readonly HttpClient _web = new() { Timeout = TimeSpan.FromMinutes(10) };
    private const string Package = "superexp-trasmettitore-windows-x64.exe";
    private readonly Updates _updates;
    private readonly ToolStripItem _updateItem;
    private readonly System.Windows.Forms.Timer _hourly = new() { Interval = 60 * 60 * 1000 };

    public Agent(EventWaitHandle show, bool visible)
    {
        _ = _ui.Handle; // va creata in questo thread
        var menu = new ContextMenuStrip();
        menu.Items.Add("Apri SuperExp", null, (_, _) => OpenWindow());
        _updateItem = menu.Items.Add("Aggiorna", null, (_, _) => { OpenWindow(); _window!.InstallUpdate(); });
        _updateItem.Visible = false;
        menu.Items.Add("Esci", null, (_, _) => ExitThread());
        _tray = new NotifyIcon { Icon = AppIcon.Load(), Text = "SuperExp", ContextMenuStrip = menu, Visible = true };
        _tray.MouseClick += (_, e) => { if (e.Button == MouseButtons.Left) OpenWindow(); };
        _tray.BalloonTipClicked += (_, _) => OpenWindow();
        _show = ThreadPool.RegisterWaitForSingleObject(show, (_, _) => _ui.BeginInvoke(OpenWindow), null, Timeout.Infinite, false);
        _rescan.Tick += (_, _) =>
        {
            // Dopo un passaggio in un launcher qualcosa si sta forse installando: deve comparire presto.
            if (_rescan.Interval == Often && DateTimeOffset.UtcNow - _launcherAt > LongestDownload) _rescan.Interval = Seldom;
            // Ma non durante una partita, quando il PC serve tutto al gioco.
            if (_rescan.Interval == Often && _host?.Launches.Running is { } open && _games?.Find(open)?.Launcher is null) return;
            Rescan();
        };
        _updates = new Updates(_web, Version);
        _hourly.Tick += (_, _) => { CheckUpdate(); CheckAndroidApp(); };
        _hourly.Start();
        CheckUpdate();
        CheckAndroidApp();
        Start();
        if (visible) OpenWindow();
    }

    public static string Version { get; } =
        typeof(Agent).Assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()!.InformationalVersion.Split('+')[0];

    /// <summary>Versione più nuova da installare, se c'è.</summary>
    public string? Update { get; private set; }

    /// <summary>Da dove un telefono o un tablet scarica subito l'app Android. Senza rete non c'è.</summary>
    public Uri? AndroidApp { get; private set; }

    public Host? Host => _host;
    /// <summary>Problema da spiegare nella finestra, se il servizio non è partito.</summary>
    public string? Trouble { get; private set; }
    public string? PlayingTitle => _host?.Launches.Running is { } id ? _games?.Find(id)?.Title : null;

    public GameSources? Games => _games;
    public StoreSources? Stores => _stores;

    private async void Start()
    {
        try
        {
            var host = await Host.StartAsync(new HostOptions(AppFolders.Data, Setup.ServicePort, IPAddress.Any));
            _games = new GameSources(host.Catalog);
            _stores = new StoreSources(host.Catalog);
            host.StoreArtwork = _stores.ArtworkAsync;
            _discovery = new Discovery(Setup.ServicePort, Environment.MachineName, probe: host.Probe);
            _bridge = new BridgeServer(Program.BridgePipe, stop => _ui.InvokeAsync(async _ => await PlayAsync(stop)));
            host.CloseRequested += CloseGame;
            host.SleepRequested += Sleep;
            host.PinRequested = SendPinAsync;
            host.Tuner = new ApolloTuner(() => host.Launches.Running is not null);
            host.UninstallRequested += Uninstall;
            _host = host;
            _ = CheckApolloAsync();
            _rescan.Start();
            Rescan();
            Log.Write("SuperExp attivo.");
        }
        catch (Exception e)
        {
            Trouble = "SuperExp non riesce a usare la rete. Chiudi le altre copie e riaprilo.";
            Log.Write($"Avvio non riuscito: {e}");
        }
        _window?.Push();
    }

    public async void Rescan()
    {
        if (_games is null) return;
        try { await _games.RefreshAsync(_stop.Token); }
        catch (OperationCanceledException) { }
        catch (Exception e) { Log.Write($"Ricerca dei giochi non riuscita: {e}"); }
        _window?.Push();
        // Il catalogo sono decine di richieste: mai mentre si gioca.
        if (_host?.Launches.Running is not null) return;
        try { await _stores!.RefreshAsync(_stop.Token); }
        catch (OperationCanceledException) { }
        catch (Exception e) { Log.Write($"Catalogo non aggiornato: {e.Message}"); }
        _window?.Push();
    }

    /// <returns>Il motivo, da mostrare, se non si può.</returns>
    public async Task<string?> ConnectSteamAsync(string? key)
    {
        try
        {
            if (_stores is null) return "SuperExp non è ancora pronto. Riprova tra poco.";
            if (key is not null) return await _stores.ConnectSteamAsync(key, _stop.Token);
            await _stores.DisconnectSteamAsync(_stop.Token);
            return null;
        }
        catch (OperationCanceledException) { return null; }
        catch (Exception e)
        {
            Log.Write($"Collegamento a Steam non riuscito: {e.Message}");
            return "Non sono riuscito a salvare la chiave su questo PC.";
        }
    }

    private async void CheckUpdate()
    {
        var found = await _updates.CheckAsync(Package, _stop.Token).ContinueWith(t => t.IsCompletedSuccessfully ? t.Result : null, TaskScheduler.Default);
        if (found is null || found == Update) return;
        Update = found;
        _ui.BeginInvoke(() =>
        {
            (_updateItem.Text, _updateItem.Visible) = ($"Aggiorna alla versione {found}", true);
            _tray.ShowBalloonTip(10_000, "SuperExp", $"È disponibile la versione {found}. Fai clic per aggiornare.", ToolTipIcon.Info);
            _window?.Push();
        });
    }

    private async void CheckAndroidApp()
    {
        try { AndroidApp = await _updates.LatestAsync("superexp-ricevitore-android.apk", _stop.Token) ?? AndroidApp; }
        catch (OperationCanceledException) { return; }
        _window?.Push();
    }

    /// <summary>Scarica l'installer, ne controlla l'impronta e lascia che sostituisca questa copia. Mai durante una partita.</summary>
    public async Task<bool> InstallUpdateAsync()
    {
        if (Update is not { } version || _host?.Launches.Running is not null) return false;
        var folder = Directory.CreateTempSubdirectory("superexp-").FullName;
        if (await _updates.DownloadAsync(version, Package, folder, _stop.Token) is not { } installer) return false;
        Process.Start(new ProcessStartInfo(installer) { ArgumentList = { "/SILENT", "/NORESTART" } })?.Dispose();
        ExitThread();
        return true;
    }

    /// <summary>Se SuperExp può abbinare da solo i dispositivi ad Apollo.</summary>
    public ApolloAccess ApolloAccess { get; private set; }

    /// <summary>Dispositivo che aspetta la password di Apollo per abbinarsi. Senza, la finestra non la chiede: non serve a niente.</summary>
    public string? AwaitingPassword { get; private set; }

    /// <summary>Dispositivo che aspettava la password e ora può riprovare.</summary>
    public string? CanRetry { get; private set; }

    /// <summary>La password appena scritta non è quella di Apollo.</summary>
    public bool WrongPassword { get; private set; }

    /// <summary>Entra in Apollo, e se è nuovo gli dà una password. Con <paramref name="written"/> prova quella scritta dall'utente.</summary>
    public async Task<ApolloAccess> CheckApolloAsync(ApolloLogin? written = null)
    {
        try
        {
            ApolloAccess = await (written is null ? _apollo.OpenAsync(_stop.Token) : _apollo.UseAsync(written, _stop.Token));
            WrongPassword = written is not null && ApolloAccess == ApolloAccess.NeedsPassword;
            if (ApolloAccess == ApolloAccess.Ready) (CanRetry, AwaitingPassword) = (AwaitingPassword ?? CanRetry, null);
        }
        catch (OperationCanceledException) { }
        catch (Exception e) { Log.Write($"Accesso ad Apollo non riuscito: {e.Message}"); }
        _window?.Push();
        return ApolloAccess;
    }

    /// <summary>Per chi non ricorda la password di Apollo: ne crea una nuova. I dispositivi già abbinati restano.</summary>
    public async Task<SetupOutcome> RenewApolloPasswordAsync()
    {
        // Apollo si riavvia, e con lui si chiuderebbe lo streaming di chi sta giocando.
        if (_host?.Launches.Running is not null || Apollo.IsStreaming) return SetupOutcome.Busy;
        var (login, salt, seal) = ApolloPassword.Create();
        if (await Setup.RequestPasswordAsync(salt, seal) is var outcome and not SetupOutcome.Ready) return outcome;
        // La sua pagina risponde qualche secondo dopo il riavvio.
        for (var i = 0; i < 30 && await CheckApolloAsync(login) == ApolloAccess.Unavailable; i++) await Task.Delay(1000);
        return ApolloAccess == ApolloAccess.Ready ? SetupOutcome.Ready : SetupOutcome.Failed;
    }

    private async Task<PinOutcome> SendPinAsync(string pin, string device, CancellationToken cancel)
    {
        var outcome = await _apollo.SendPinAsync(pin, device, cancel);
        if (outcome == PinOutcome.NeedsPassword && AwaitingPassword is null)
            _ui.BeginInvoke(() => _tray.ShowBalloonTip(10_000, "SuperExp", $"{device} aspetta la password di Apollo. Fai clic per continuare.", ToolTipIcon.Info));
        AwaitingPassword = outcome == PinOutcome.NeedsPassword ? device : null; // la finestra si aggiorna da sola
        if (outcome == PinOutcome.Accepted) CanRetry = null;
        if (outcome != PinOutcome.NotAskedYet) Log.Write($"Abbinamento di Moonlight: {outcome}.");
        return outcome;
    }

    private async Task<int> PlayAsync(CancellationToken stop)
    {
        var desk = _host!.Launches;
        if (desk.Take() is not { } asked || _games!.Find(asked.Id, asked.Game) is not { } game)
        {
            Log.Write("Il ponte è stato aperto senza un gioco prenotato.");
            return 3;
        }

        _watching?.Cancel();
        _cover?.Close();
        var id = desk.Running = asked.Id;
        if (game.Launcher is null) _games.Played(id);
        else (_rescan.Interval, _launcherAt) = (Often, DateTimeOffset.UtcNow);
        _window?.Push();
        var cover = _cover = new Cover(game, _games);
        try
        {
            var outcome = await cover.PlayAsync(stop);
            if (game.Launcher is null) _games.Played(id);
            await LeftAsync(game);
            return outcome;
        }
        catch (OperationCanceledException)
        {
            // Apollo ha chiuso la sessione ma il gioco può essere ancora aperto: va detto ai ricevitori.
            if (game.Launcher is null) WatchUntilClosed(game);
            else await LeftAsync(game);
            throw;
        }
        catch (Exception e)
        {
            Log.Write($"Partita interrotta: {e.Message}");
            desk.Running = null;
            cover.Close();
            throw;
        }
        finally
        {
            Rescan();
        }
    }

    /// <summary>La sessione è finita. Da un launcher si può aver aperto un gioco, che resta aperto come gli altri.</summary>
    private async Task LeftAsync(BridgeTarget target)
    {
        var opened = target.Launcher is null ? null : await Task.Run(_games!.Open);
        _host!.Launches.Running = opened?.Id;
        if (opened is not null) WatchUntilClosed(opened);
    }

    private async void WatchUntilClosed(BridgeTarget game)
    {
        var watching = _watching = CancellationTokenSource.CreateLinkedTokenSource(_stop.Token);
        try
        {
            while (await Task.Run(() => GameProbe.Sample(game.Owns).GameRunning, watching.Token))
                await Task.Delay(TimeSpan.FromSeconds(5), watching.Token);
            _host!.Launches.Running = null;
            _window?.Push();
        }
        catch (OperationCanceledException) { }
    }

    // Arriva dal servizio di rete: si risponde subito e il ricevitore segue lo stato. A dire che è chiuso ci pensa chi conduce la partita.
    private void CloseGame(string id) => _ = Task.Run(async () =>
    {
        if (_games?.Find(id) is not { } game) return;
        if (game.Launcher is not null)
        {
            _ui.BeginInvoke(() => _cover?.LeaveLauncher());
            return;
        }
        Log.Write($"Chiusura di {game.Title} chiesta da un ricevitore.");
        try
        {
            if (!await GameProbe.CloseAsync(game.Owns, TimeSpan.FromSeconds(10), _stop.Token)) Log.Write($"{game.Title} non si è chiuso.");
        }
        catch (OperationCanceledException) { }
        catch (Exception e) { Log.Write($"Chiusura non riuscita: {e.Message}"); }
    });

    private void Uninstall(string id) => _ = Task.Run(async () =>
    {
        Log.Write($"Disinstallazione di {id} chiesta da un ricevitore.");
        try
        {
            if (await XboxLibrary.RemoveAsync(id, _stop.Token) is { } trouble) Log.Write($"Disinstallazione non riuscita: {trouble}");
        }
        catch (OperationCanceledException) { }
        catch (Exception e) { Log.Write($"Disinstallazione non riuscita: {e.Message}"); }
        _ui.BeginInvoke(Rescan);
    });

    private void Sleep() => _ = Task.Run(async () =>
    {
        Log.Write("Sospensione chiesta da un ricevitore.");
        await Task.Delay(1000); // la risposta deve partire prima
        if (!Application.SetSuspendState(PowerState.Suspend, force: false, disableWakeEvent: false)) Log.Write("Windows non ha sospeso il PC.");
    });

    private void OpenWindow()
    {
        if (_window is null)
        {
            _window = new MainWindow(this);
            _window.FormClosed += (_, _) => _window = null;
            _window.Show();
        }
        CheckAndroidApp();
        CheckUpdate(); // chi apre la finestra deve vedere subito se c'è una versione nuova
        if (_window.WindowState == FormWindowState.Minimized) _window.WindowState = FormWindowState.Normal;
        _window.Activate();
    }

    protected override void ExitThreadCore()
    {
        _tray.Visible = false;
        _stop.Cancel();
        base.ExitThreadCore();
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            _show.Unregister(null);
            _rescan.Dispose();
            _hourly.Dispose();
            _web.Dispose();
            _tray.Dispose();
            _discovery?.Dispose();
            _ui.Dispose();
        }
        base.Dispose(disposing);
    }
}

internal static class AppIcon
{
    public static Icon Load() => new(typeof(AppIcon).Assembly.GetManifestResourceStream("superexp.ico")!);
}
