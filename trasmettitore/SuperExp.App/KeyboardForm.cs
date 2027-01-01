using SuperExp.Core.Pad;

namespace SuperExp.App;

/// <summary>La tastiera disegnata sullo schermo. Non prende mai il primo piano: le lettere devono arrivare al launcher.</summary>
internal sealed class KeyboardForm : Form
{
    private static readonly Color Background = Color.FromArgb(15, 20, 27), Key = Color.FromArgb(34, 42, 54), Text1 = Color.FromArgb(195, 204, 224);

    private ScreenKeyboard? _keys;
    private (int, int, bool, bool) _drawn;

    public KeyboardForm()
    {
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        ShowInTaskbar = false;
        DoubleBuffered = true;
        BackColor = Background;
    }

    /// <summary>Mostra la tastiera, oppure la toglie se è null.</summary>
    public void Show(ScreenKeyboard? keys)
    {
        if (keys is null)
        {
            if (Visible) Hide();
            _keys = null;
            return;
        }
        var drawn = (keys.Row, keys.Column, keys.Shift, keys.ShowsSymbols);
        if (_keys == keys && _drawn == drawn) return;
        if (_keys != keys)
        {
            var screen = Screen.PrimaryScreen!.Bounds;
            var height = (int)(screen.Height * .42);
            // Il puntatore sta sulla casella appena scelta: la tastiera va dall'altra parte.
            var top = Cursor.Position.Y > screen.Top + screen.Height / 2 ? screen.Top : screen.Bottom - height;
            Bounds = new Rectangle(screen.Left, top, screen.Width, height);
        }
        (_keys, _drawn) = (keys, drawn);
        if (!Visible) Show();
        Invalidate();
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

    protected override void OnPaint(PaintEventArgs e)
    {
        base.OnPaint(e);
        if (_keys is not { } keys) return;
        var rows = keys.Rows;
        var gap = ClientSize.Height * .025f;
        var high = (ClientSize.Height * .86f - gap) / rows.Count - gap;
        var wide = high * 1.5f;
        var left = (ClientSize.Width - rows[0].Length * (wide + gap) + gap) / 2;
        using var letter = new Font("Segoe UI Semibold", high * .42f, GraphicsUnit.Pixel);
        using var note = new Font("Segoe UI", ClientSize.Height * .05f, GraphicsUnit.Pixel);
        const TextFormatFlags centred = TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPrefix | TextFormatFlags.NoPadding;
        for (var r = 0; r < rows.Count; r++)
            for (var c = 0; c < rows[r].Length; c++)
            {
                var key = Rectangle.Round(new RectangleF(left + c * (wide + gap), gap + r * (high + gap), wide, high));
                var chosen = (r, c) == (keys.Row, keys.Column);
                using var fill = new SolidBrush(chosen ? Color.White : Key);
                e.Graphics.FillRectangle(fill, key);
                TextRenderer.DrawText(e.Graphics, rows[r][c].ToString(), letter, key, chosen ? Color.Black : Color.White, centred);
            }
        var legend = new Rectangle(0, (int)(ClientSize.Height * .87), ClientSize.Width, (int)(ClientSize.Height * .11));
        TextRenderer.DrawText(e.Graphics, "A  Scrivi     X  Cancella     Y  Spazio     L1  Maiuscola     R1  Simboli     Menu  Invio     B  Chiudi", note, legend, Text1, centred);
    }
}
