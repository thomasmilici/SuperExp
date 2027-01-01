using System.Diagnostics;
using System.Reflection;
using System.Text;
using System.Text.Json;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;
using QRCoder;
using SuperExp.Core.Apollo;
using SuperExp.Servizio;

namespace SuperExp.App;

/// <summary>
/// Finestra del trasmettitore. La pagina è dentro il programma e parla solo con lui:
/// nessun indirizzo esterno, nessun comando oltre a quelli elencati in <see cref="Receive"/>.
/// </summary>
internal sealed class MainWindow : Form
{
    // Il dominio ".example" non esiste su Internet: le richieste non escono mai dal PC.
    private const string Origin = "https://superexp.example/";
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);

    private readonly Agent _agent;
    private readonly WebView2 _web = new() { Dock = DockStyle.Fill, DefaultBackgroundColor = Color.FromArgb(15, 20, 27) };
    private readonly System.Windows.Forms.Timer _timer = new() { Interval = 500 };
    private string? _sent, _gameTrouble, _steamTrouble;
    private SetupOutcome _outcome, _passwordOutcome;
    private bool _steamWait, _ready, _preparing, _renewing, _updating, _updateFailed, _apolloRunning, _prepared, _outdated, _tunable;

    public MainWindow(Agent agent)
    {
        _agent = agent;
        Text = "SuperExp";
        Icon = AppIcon.Load();
        BackColor = _web.DefaultBackgroundColor;
        AutoScaleMode = AutoScaleMode.Dpi;
        ClientSize = new Size(1120, 720);
        MinimumSize = new Size(900, 620);
        StartPosition = FormStartPosition.CenterScreen;
        Controls.Add(_web);
        _timer.Tick += (_, _) => Push();
    }

    protected override async void OnLoad(EventArgs e)
    {
        base.OnLoad(e);
        try
        {
            var environment = await CoreWebView2Environment.CreateAsync(null, Path.Combine(AppFolders.Data, "finestra"));
            await _web.EnsureCoreWebView2Async(environment);
            var core = _web.CoreWebView2;
            core.Settings.AreDevToolsEnabled = false;
            core.Settings.AreDefaultContextMenusEnabled = false;
            core.Settings.IsStatusBarEnabled = false;
            core.Settings.AreHostObjectsAllowed = false;
            core.NewWindowRequested += (_, a) => a.Handled = true;
            core.NavigationStarting += (_, a) => a.Cancel = !a.Uri.StartsWith(Origin, StringComparison.Ordinal);
            core.AddWebResourceRequestedFilter("*", CoreWebView2WebResourceContext.All);
            core.WebResourceRequested += (_, a) => a.Response = Respond(core.Environment, a.Request.Uri);
            core.WebMessageReceived += (_, a) => { if (a.Source.StartsWith(Origin, StringComparison.Ordinal)) Receive(a.WebMessageAsJson); };
            core.Navigate(Origin + "index.html");
        }
        catch (Exception error)
        {
            Log.Write($"Finestra non disponibile: {error}");
            MessageBox.Show(this, "Per questa finestra serve Microsoft Edge WebView2, che si scarica dal sito Microsoft. SuperExp continua comunque a funzionare.", "SuperExp");
            Close();
        }
    }

    protected override void OnFormClosed(FormClosedEventArgs e)
    {
        _agent.Host?.Pairing.Close();
        _timer.Dispose();
        base.OnFormClosed(e);
    }

    private CoreWebView2WebResourceResponse Respond(CoreWebView2Environment environment, string address)
    {
        var path = address.StartsWith(Origin, StringComparison.Ordinal) ? address[Origin.Length..].Split('?', '#')[0] : "";
        const string cover = "locandine/";
        var content = path.StartsWith(cover, StringComparison.Ordinal)
            ? _agent.Host?.Catalog.FileOf(path[cover.Length..]) is { } file && File.Exists(file) ? File.OpenRead(file) : null
            : path == "android.svg" && _agent.AndroidApp is { } app ? QrCode(app)
            : Assembly.GetExecutingAssembly().GetManifestResourceStream("pagina/" + path);
        if (content is null) return environment.CreateWebResourceResponse(null, 404, "Not Found", "");
        var type = Path.GetExtension(path) switch
        {
            ".html" => "text/html; charset=utf-8",
            ".css" => "text/css; charset=utf-8",
            ".js" => "text/javascript; charset=utf-8",
            ".svg" => "image/svg+xml",
            ".ttf" => "font/ttf",
            _ => "image/jpeg",
        };
        return environment.CreateWebResourceResponse(content, 200, "OK", $"Content-Type: {type}\r\nX-Content-Type-Options: nosniff");
    }

    // Poca correzione degli errori: su uno schermo basta, e con un indirizzo lungo tiene i quadretti grandi.
    private static MemoryStream QrCode(Uri address)
    {
        using var data = QRCodeGenerator.GenerateQrCode(address.ToString(), QRCodeGenerator.ECCLevel.L);
        using var code = new SvgQRCode(data);
        return new(Encoding.UTF8.GetBytes(code.GetGraphic(1, "#000", "#fff", sizingMode: SvgQRCode.SizingMode.ViewBoxAttribute)));
    }

    private void Receive(string message)
    {
        using var document = JsonDocument.Parse(message);
        var root = document.RootElement;
        string Text(string name) => root.TryGetProperty(name, out var v) && v.ValueKind == JsonValueKind.String ? v.GetString()! : "";
        var host = _agent.Host;
        switch (Text("comando"))
        {
            case "pronta":
                _ready = true;
                _sent = null;
                _timer.Start();
                _ = _agent.CheckApolloAsync();
                break;
            case "pagina":
                // Gli abbinamenti si accettano solo con la pagina giusta davanti agli occhi.
                if (Text("nome") == "aggiungi") host?.Pairing.Open(); else host?.Pairing.Close();
                break;
            case "conferma": host?.Pairing.Confirm(Text("id")); break;
            case "rifiuta": host?.Pairing.Reject(Text("id")); break;
            case "togli": host?.Devices.Remove(Text("id")); break;
            case "copia" when Text("testo") is { Length: > 0 and < 500 } text: Clipboard.SetText(text); break;
            case "avvio": Autostart.Enabled = root.TryGetProperty("attivo", out var on) && on.ValueKind == JsonValueKind.True; break;
            case "cerca": _agent.Rescan(); break;
            // I messaggi aspettano: una finestra di scelta aperta qui dentro bloccherebbe la pagina.
            case "scegli": BeginInvoke(() => Choose("Scegli il programma del gioco", games => games.AddManual)); break;
            case "scegli-launcher": BeginInvoke(() => Choose("Scegli il programma del launcher", games => games.AddLauncher)); break;
            case "rinomina": _agent.Games?.RenameManual(Text("id"), Text("nome")); _agent.Rescan(); break;
            case "dimentica": _agent.Games?.RemoveManual(Text("id")); _agent.Rescan(); break;
            case "steam-pagina": Process.Start(new ProcessStartInfo("https://steamcommunity.com/dev/apikey") { UseShellExecute = true })?.Dispose(); break;
            case "steam-collega": ConnectSteam(Text("chiave")); break;
            case "steam-scollega": ConnectSteam(null); break;
            case "prepara": Prepare(); break;
            case "apollo-entra": _ = _agent.CheckApolloAsync(new ApolloLogin(Text("nome"), Text("password"))); break;
            case "apollo-nuova": RenewPassword(); break;
            case "apollo-copia" when ApolloDoor.Read() is { } login: Clipboard.SetText(login.Password); break;
            case "apollo-apri": Process.Start(new ProcessStartInfo(Apollo.WebPage.ToString()) { UseShellExecute = true })?.Dispose(); break;
            case "aggiorna": InstallUpdate(); break;
        }
        Push();
    }

    private void Choose(string title, Func<GameSources, Func<string, string?>> add)
    {
        using var choice = new OpenFileDialog { Title = title, Filter = "Programmi (*.exe)|*.exe", DereferenceLinks = true };
        if (choice.ShowDialog(this) != DialogResult.OK || _agent.Games is not { } games) return;
        _gameTrouble = add(games)(choice.FileName);
        if (_gameTrouble is null) _agent.Rescan(); else Push();
    }

    private async void ConnectSteam(string? key)
    {
        if (_steamWait) return;
        (_steamWait, _steamTrouble) = (true, null);
        Push();
        _steamTrouble = await _agent.ConnectSteamAsync(key);
        _steamWait = false;
        if (!IsDisposed) Push();
    }

    public async void InstallUpdate()
    {
        if (_updating) return;
        (_updating, _updateFailed) = (true, false);
        Push();
        var ok = await _agent.InstallUpdateAsync();
        (_updating, _updateFailed) = (ok, !ok);
        if (!IsDisposed) Push();
    }

    private async void Prepare()
    {
        if (_preparing) return;
        // Apollo si riavvia, e con lui si chiuderebbe lo streaming di chi sta giocando.
        if (Apollo.IsStreaming)
        {
            _outcome = SetupOutcome.Busy;
            Push();
            return;
        }
        (_preparing, _outcome) = (true, SetupOutcome.Ready);
        Push();
        _outcome = await Setup.RequestAsync();
        if (_outcome == SetupOutcome.Ready)
        {
            if (!Autostart.Enabled) Autostart.Enabled = true;
            // Apollo è appena ripartito: la sua pagina risponde dopo qualche secondo.
            for (var i = 0; i < 20 && await _agent.CheckApolloAsync() == ApolloAccess.Unavailable; i++) await Task.Delay(1000);
        }
        _preparing = false;
        if (!IsDisposed) Push();
    }

    private async void RenewPassword()
    {
        if (_renewing) return;
        (_renewing, _passwordOutcome) = (true, SetupOutcome.Ready);
        Push();
        _passwordOutcome = await _agent.RenewApolloPasswordAsync();
        _renewing = false;
        if (!IsDisposed) Push();
    }

    /// <summary>Manda alla pagina lo stato, se è cambiato.</summary>
    public async void Push()
    {
        if (!_ready || IsDisposed) return;
        // Registro, file e servizio si leggono fuori dal thread della finestra.
        (_apolloRunning, _prepared, _outdated, _tunable, var installed) = await Task.Run(() => (Apollo.IsRunning, Setup.IsDone, Setup.IsOutdated, ApolloTuner.IsInstalled, Apollo.Folder is not null));
        if (IsDisposed) return;
        var host = _agent.Host;
        var state = JsonSerializer.Serialize(new
        {
            pc = Environment.MachineName,
            versione = Agent.Version,
            attivo = host is not null,
            problema = _agent.Trouble,
            apollo = new
            {
                installato = installed,
                attivo = _apolloRunning,
                aspetta = _agent.AwaitingPassword,
                riprova = _agent.CanRetry,
                rinnovo = _renewing,
                esitoRinnovo = _passwordOutcome.ToString(),
                sbagliata = _agent.WrongPassword,
                nostra = _agent.ApolloAccess == ApolloAccess.Ready && ApolloDoor.Read()?.Name == ApolloWeb.OwnName,
            },
            esito = _outcome.ToString(),
            preparato = _prepared,
            daAggiornare = _outdated,
            regolabile = _tunable,
            preparazione = _preparing,
            aggiornamento = _agent.Update,
            android = _agent.AndroidApp,
            indirizzi = HomeNetwork.Own(),
            inAggiornamento = _updating,
            aggiornamentoFallito = _updateFailed,
            avvio = Autostart.Enabled,
            inCorso = _agent.PlayingTitle,
            giochi = host?.Catalog.Library.Games.Select(g => new { id = g.Id, titolo = g.Title, locandina = g.Cover, fonte = g.Id.Split(':')[0] }) ?? [],
            launcher = host?.Catalog.Launchers.Select(l => new { id = l.Id, titolo = l.Name, mio = _agent.Games?.IsManual(l.Id) ?? false }) ?? [],
            problemaGioco = _gameTrouble,
            steam = new
            {
                presente = host?.Catalog.Launchers.Any(l => l.Id == "launcher:steam") ?? false,
                collegato = _agent.Stores?.SteamConnected ?? false,
                giochi = _agent.Stores?.SteamGames ?? 0,
                attesa = _steamWait,
                problema = _steamTrouble,
            },
            dispositivi = host?.Devices.All.Select(d => new { id = d.Id, nome = d.Name }) ?? [],
            richiesta = host?.Pairing.Pending is { } p ? new { id = p.Id, nome = p.Name, codice = p.Code } : null,
        }, Json);
        if (state == _sent) return;
        _sent = state;
        _web.CoreWebView2.PostWebMessageAsJson(state);
    }
}
