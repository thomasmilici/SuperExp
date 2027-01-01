using System.Diagnostics;
using System.Drawing.Drawing2D;
using SuperExp.Core.Sessions;

namespace SuperExp.App;

/// <summary>
/// Copre lo schermo ogni volta che davanti non c'è il gioco, così sulla TV il desktop non si vede.
/// Il doppio clic la toglie, per chi si trova alla scrivania.
/// </summary>
internal sealed class Cover : Form
{
    private static readonly TimeSpan GiveUpAfter = TimeSpan.FromMinutes(10);
    // Dopo il gioco Apollo impiega qualche secondo a chiudere: intanto il desktop resta coperto.
    private static readonly TimeSpan LongestGoodbye = TimeSpan.FromSeconds(15);

    private readonly BridgeTarget _game;
    private readonly GameSources _games;
    private readonly PadMouse? _mouse;
    private readonly DateTimeOffset _startedAt = DateTimeOffset.UtcNow;
    private readonly GameSession _session;
    private readonly CoverRule _rule;
    private readonly RaiseRule _raise = new();
    private readonly TaskCompletionSource<int> _outcome = new();
    private readonly System.Windows.Forms.Timer _timer = new() { Interval = 250 };
    private readonly ForegroundWatcher _foreground;
    private readonly Image? _art;
    private DateTimeOffset? _finishedAt;
    private string? _lastRaise, _lastScreens;
    private bool _dismissed, _sampling, _again;

    /// <param name="games">Da un launcher si può aprire un gioco: va riconosciuto.</param>
    public Cover(BridgeTarget game, GameSources games)
    {
        _game = game;
        _games = games;
        _mouse = game.Launcher is { } launcher ? new PadMouse(launcher.UsesPad) : null;
        _session = new GameSession(_startedAt);
        _rule = new CoverRule(_startedAt);
        _art = LoadArt(game.Hero);
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        BackColor = Color.FromArgb(15, 20, 27);
        Bounds = Screen.PrimaryScreen!.Bounds;
        using (var empty = new Bitmap(32, 32)) Cursor = new Cursor(empty.GetHicon()); // sulla TV il puntatore non serve
        DoubleClick += (_, _) => { _dismissed = true; Hide(); Log.Write("Copertura tolta a mano."); };
        _timer.Tick += (_, _) => Check();
        // Il timer da solo lascerebbe vedere il desktop fino al controllo successivo.
        _foreground = new ForegroundWatcher(Check);
    }

    /// <summary>
    /// Apre il gioco e termina quando si chiude. Da chiamare nel thread della finestra.
    /// Se si annulla, il gioco resta aperto: lo chiude solo chi gioca, dal ricevitore.
    /// </summary>
    public async Task<int> PlayAsync(CancellationToken stop)
    {
        Show();
        using var _ = stop.Register(() =>
        {
            _outcome.TrySetCanceled(stop);
            if (IsHandleCreated && !IsDisposed) BeginInvoke(Close);
        });
        if (_game.Launcher is null && (await Task.Run(() => GameProbe.Sample(_game.Owns), stop)).GameRunning)
        {
            Log.Write($"{_game.Title} è già aperto: mi aggancio.");
        }
        else
        {
            Log.Write($"Avvio {_game.Title}.");
            _timer.Start(); // un launcher da aprire prima può metterci un minuto
            await _game.Launch(stop);
        }
        _timer.Start();
        return await _outcome.Task;
    }

    /// <summary>Chiude la sessione di un launcher senza chiudere il launcher.</summary>
    public void LeaveLauncher()
    {
        if (_game.Launcher is not null && _finishedAt is null && !IsDisposed) Finish(0, "Launcher lasciato dal ricevitore.", Apollo.IsStreaming);
    }

    protected override bool ShowWithoutActivation => true;

    protected override CreateParams CreateParams
    {
        get
        {
            const int topMost = 0x8, toolWindow = 0x80, noActivate = 0x08000000;
            var p = base.CreateParams;
            p.ExStyle |= topMost | toolWindow | noActivate;
            return p;
        }
    }

    protected override void OnFormClosed(FormClosedEventArgs e)
    {
        _timer.Dispose();
        _foreground.Dispose();
        _mouse?.Dispose();
        _outcome.TrySetResult(1);
        base.OnFormClosed(e);
        _art?.Dispose();
    }

    private async void Check()
    {
        if (IsDisposed || !_timer.Enabled) return;
        if (_sampling)
        {
            _again = true;
            return;
        }
        _sampling = true;
        try
        {
            do
            {
                _again = false;
                var (sample, behind, launcherInFront, streaming) = await Task.Run(Look);
                if (IsDisposed) return;
                Apply(sample, behind, streaming);
                if (_mouse is not null) _mouse.Active = launcherInFront && streaming && !Visible && _finishedAt is null;
            }
            while (_again && !IsDisposed);
        }
        catch (Exception error)
        {
            Log.Write($"Controllo saltato: {error.Message}");
        }
        finally
        {
            _sampling = false;
        }
    }

    private (SessionSample Sample, nint Behind, bool LauncherInFront, bool Streaming) Look()
    {
        var streaming = Apollo.IsStreaming;
        if (_game.Launcher is null)
        {
            var (game, hidden) = GameProbe.Look(_game.Owns);
            return (game, hidden, false, streaming);
        }
        var (launcher, behind) = GameProbe.LookAtLauncher(_game.Owns);
        if (launcher.GameInFront)
        {
            GameProbe.FillFront();
            return (launcher, 0, true, streaming);
        }
        // Un gioco aperto dal launcher vale come il launcher: la sessione continua e il controller resta al gioco.
        // Qualche launcher sparisce mentre il gioco si carica: solo allora si cercano tutti i giochi, che costa di più.
        var opened = _games.Of(GameProbe.FrontProcess) ?? (launcher.GameRunning ? null : _games.Open());
        if (opened is not null && GameProbe.Look(opened.Owns) is { Sample.GameRunning: true } played) return (played.Sample, played.Behind, false, streaming);
        return (launcher, behind, false, streaming);
    }

    private void Apply(SessionSample sample, nint behind, bool streaming)
    {
        if (_finishedAt is { } finished)
        {
            if (!streaming || sample.At - finished > LongestGoodbye) Close();
            return;
        }

        LogScreens();
        var before = _session.State;
        var state = _session.Update(sample);
        if (state != before) Log.Write($"{before} -> {state} dopo {(sample.At - _startedAt).TotalSeconds:F1} s");

        if (state == SessionState.Exited) { Finish(0, _game.Launcher is null ? "Gioco chiuso." : "Launcher chiuso.", streaming); return; }
        // Un gioco aspetta chi si scollega, un launcher no: resterebbe aperto sul PC senza motivo.
        if (_game.Launcher is not null && (!_rule.Covers(sample.At, streaming) || state == SessionState.NeedsAttention && !sample.GameRunning))
        {
            Finish(state == SessionState.NeedsAttention ? 2 : 0, "Sessione del launcher finita.", streaming);
            return;
        }
        if (state == SessionState.NeedsAttention && !sample.GameRunning && sample.At - _startedAt >= GiveUpAfter)
        {
            Finish(2, "Il gioco non è mai partito.", streaming);
            return;
        }

        var covered = _rule.Covers(sample.At, streaming) && !_dismissed;
        if (_raise.Raises(sample.At, covered, behind != 0)) Raise(behind);

        // Se serve attenzione la finestra del launcher deve potersi vedere. Se invece il gioco c'è ed è solo rimasto dietro, il desktop resta coperto.
        var showLauncher = state == SessionState.NeedsAttention && behind == 0;
        SetCover(covered && !showLauncher && !sample.GameInFront);
    }

    private void Raise(nint window)
    {
        var front = GameProbe.InFront();
        var outcome = GameProbe.Raise(window) ? $"Gioco portato davanti a {front}." : $"Il gioco resta dietro a {front}.";
        if (outcome != _lastRaise) Log.Write(outcome); // si riprova ogni secondo: nel registro basta una volta
        _lastRaise = outcome;
    }

    // Se sulla TV non si vede niente, di solito il gioco è su un altro schermo: dal registro si deve capire.
    private void LogScreens()
    {
        var screens = string.Join(", ", Screen.AllScreens.Select(s => $"{s.Bounds.Width}x{s.Bounds.Height}{(s.Primary ? " principale" : "")}"));
        if (screens != _lastScreens) Log.Write($"Schermi accesi: {screens}.");
        _lastScreens = screens;
    }

    private void SetCover(bool show)
    {
        var screen = Screen.PrimaryScreen!.Bounds; // cambia quando Apollo crea o toglie lo schermo virtuale
        if (show && Bounds != screen) Bounds = screen;
        if (show == Visible) return;
        if (show) Show(); else Hide();
        Log.Write(show ? "Copertura visibile." : "Copertura tolta.");
    }

    private void Finish(int code, string message, bool streaming)
    {
        Log.Write(message);
        _finishedAt = DateTimeOffset.UtcNow;
        if (_mouse is not null)
        {
            _mouse.Active = false;
            _ = Task.Run(() => GameProbe.PutAway(_game.Owns));
        }
        _outcome.TrySetResult(code);
        if (!streaming || _dismissed) { Close(); return; }
        Invalidate();
        SetCover(true);
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        var (w, h) = (ClientSize.Width, ClientSize.Height);
        if (_art is not null)
        {
            var scale = Math.Max((float)w / _art.Width, (float)h / _art.Height);
            var (aw, ah) = (_art.Width * scale, _art.Height * scale);
            e.Graphics.DrawImage(_art, (w - aw) / 2, (h - ah) / 2, aw, ah);
            using var shade = new LinearGradientBrush(new Rectangle(-1, 0, w + 2, h), Color.FromArgb(242, 8, 11, 16), Color.FromArgb(110, 8, 11, 16), LinearGradientMode.Horizontal);
            e.Graphics.FillRectangle(shade, ClientRectangle);
        }
        using var big = new Font("Segoe UI Semibold", h * .07f, GraphicsUnit.Pixel);
        using var small = new Font("Segoe UI", h * .028f, GraphicsUnit.Pixel);
        var left = (int)(h * .09);
        const TextFormatFlags flags = TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix;
        TextRenderer.DrawText(e.Graphics, _finishedAt is not null ? "Torno alla console" : _game.Launcher is null ? "Sto preparando" : "Sto aprendo", small, new Point(left, (int)(h * .36)), Color.FromArgb(195, 204, 224), flags);
        TextRenderer.DrawText(e.Graphics, _game.Title, big, new Rectangle(left, (int)(h * .40), w - 2 * left, (int)(h * .25)), Color.White, flags | TextFormatFlags.WordBreak);
    }

    private static Image? LoadArt(string? file)
    {
        try { return file is null ? null : Image.FromFile(file); }
        catch (Exception e) when (e is IOException or OutOfMemoryException or ArgumentException) { return null; } // immagine illeggibile: resta il fondo
    }
}
