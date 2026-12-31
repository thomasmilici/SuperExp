using System.Diagnostics;
using SuperExp.Core.Sessions;

namespace SuperExp.Prova;

/// <summary>
/// Copre lo schermo ogni volta che davanti non c'è il gioco, così sulla TV il desktop non si vede.
/// Il doppio clic la toglie, per chi si trova alla scrivania.
/// </summary>
internal sealed class Cover : Form
{
    private static readonly TimeSpan GiveUpAfter = TimeSpan.FromMinutes(10);

    private readonly BridgeTarget _game;
    private readonly DateTimeOffset _startedAt = DateTimeOffset.UtcNow;
    private readonly GameSession _session;
    private readonly System.Windows.Forms.Timer _timer = new() { Interval = 250 };
    private readonly ForegroundWatcher _foreground;
    private bool _dismissed, _sampling, _again;

    public int ExitCode { get; private set; }

    public Cover(BridgeTarget game)
    {
        _game = game;
        _session = new GameSession(_startedAt);
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        BackColor = Color.FromArgb(15, 20, 27);
        Bounds = Screen.PrimaryScreen!.Bounds;
        DoubleClick += (_, _) => { _dismissed = true; Hide(); Log.Write("Copertura tolta a mano."); };
        _timer.Tick += (_, _) => Check();
        // Il timer da solo lascerebbe vedere il desktop fino al controllo successivo.
        _foreground = new ForegroundWatcher(Check);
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

    protected override async void OnLoad(EventArgs e)
    {
        base.OnLoad(e);
        try
        {
            if ((await Task.Run(() => GameProbe.Sample(_game.Owns))).GameRunning)
            {
                Log.Write($"{_game.Title} è già aperto: mi aggancio.");
            }
            else
            {
                Log.Write($"Avvio {_game.Title}.");
                Process.Start(_game.Launch())?.Dispose();
            }
            _timer.Start();
        }
        catch (Exception error)
        {
            Finish(1, $"Avvio non riuscito: {error.Message}");
        }
    }

    private async void Check()
    {
        if (!_timer.Enabled) return;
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
                Apply(await Task.Run(() => GameProbe.Sample(_game.Owns)));
            }
            while (_again && _timer.Enabled);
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

    private void Apply(SessionSample sample)
    {
        if (IsDisposed) return;
        var before = _session.State;
        var state = _session.Update(sample);
        if (state != before) Log.Write($"{before} -> {state} dopo {(sample.At - _startedAt).TotalSeconds:F1} s");

        if (state == SessionState.Exited)
        {
            Finish(0, "Gioco chiuso: termino e lascio finire la sessione ad Apollo.");
            return;
        }
        if (state == SessionState.NeedsAttention && !sample.GameRunning && sample.At - _startedAt >= GiveUpAfter)
        {
            Finish(2, "Il gioco non è mai partito.");
            return;
        }

        // Se serve attenzione la finestra del launcher deve potersi vedere.
        var show = !_dismissed && state != SessionState.NeedsAttention && !sample.GameInFront;
        if (show == Visible) return;
        if (show)
        {
            Bounds = Screen.PrimaryScreen!.Bounds;
            Show();
        }
        else
        {
            Hide();
        }
        Log.Write(show ? "Copertura visibile." : "Copertura tolta.");
    }

    private void Finish(int code, string message)
    {
        _timer.Stop();
        _foreground.Dispose();
        ExitCode = code;
        Log.Write(message);
        Close();
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        var h = ClientSize.Height;
        using var big = new Font("Segoe UI Semibold", h * .06f, GraphicsUnit.Pixel);
        using var small = new Font("Segoe UI", h * .026f, GraphicsUnit.Pixel);
        var left = (int)(h * .09);
        TextRenderer.DrawText(e.Graphics, "Sto preparando", small, new Point(left, (int)(h * .36)), Color.FromArgb(195, 204, 224));
        TextRenderer.DrawText(e.Graphics, _game.Title, big, new Point(left, (int)(h * .40)), Color.White);
    }
}
