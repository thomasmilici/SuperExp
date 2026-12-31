using System.Net;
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
    private readonly System.Windows.Forms.Timer _rescan = new() { Interval = 10 * 60 * 1000 };
    private MainWindow? _window;
    private Host? _host;
    private Discovery? _discovery;
    private GameSources? _games;
    private BridgeServer? _bridge;
    private Cover? _cover;
    private CancellationTokenSource? _watching;

    public Agent(EventWaitHandle show, bool visible)
    {
        _ = _ui.Handle; // va creata in questo thread
        var menu = new ContextMenuStrip();
        menu.Items.Add("Apri SuperExp", null, (_, _) => OpenWindow());
        menu.Items.Add("Esci", null, (_, _) => ExitThread());
        _tray = new NotifyIcon { Icon = AppIcon.Load(), Text = "SuperExp", ContextMenuStrip = menu, Visible = true };
        _tray.MouseClick += (_, e) => { if (e.Button == MouseButtons.Left) OpenWindow(); };
        _show = ThreadPool.RegisterWaitForSingleObject(show, (_, _) => _ui.BeginInvoke(OpenWindow), null, Timeout.Infinite, false);
        _rescan.Tick += (_, _) => Rescan();
        Start();
        if (visible) OpenWindow();
    }

    public Host? Host => _host;
    /// <summary>Problema da spiegare nella finestra, se il servizio non è partito.</summary>
    public string? Trouble { get; private set; }
    public string? PlayingTitle => _host?.Launches.Running is { } id ? _games?.Find(id)?.Title : null;

    private async void Start()
    {
        try
        {
            var host = await Host.StartAsync(new HostOptions(AppFolders.Data, Setup.ServicePort, IPAddress.Any));
            _games = new GameSources(host.Catalog);
            _discovery = new Discovery(Setup.ServicePort, Environment.MachineName);
            _bridge = new BridgeServer(Program.BridgePipe, stop => _ui.InvokeAsync(async _ => await PlayAsync(stop)));
            _host = host;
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
    }

    private async Task<int> PlayAsync(CancellationToken stop)
    {
        var desk = _host!.Launches;
        if (desk.Take() is not { } id || _games!.Find(id) is not { } game)
        {
            Log.Write("Il ponte è stato aperto senza un gioco prenotato.");
            return 3;
        }

        _watching?.Cancel();
        _cover?.Close();
        desk.Running = id;
        _games.Played(id);
        _window?.Push();
        var cover = _cover = new Cover(game);
        try
        {
            var outcome = await cover.PlayAsync(stop);
            _games.Played(id);
            desk.Running = null;
            return outcome;
        }
        catch (OperationCanceledException)
        {
            // Apollo ha chiuso la sessione ma il gioco può essere ancora aperto: va detto ai ricevitori.
            WatchUntilClosed(game);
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

    private void OpenWindow()
    {
        if (_window is null)
        {
            _window = new MainWindow(this);
            _window.FormClosed += (_, _) => _window = null;
            _window.Show();
        }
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
