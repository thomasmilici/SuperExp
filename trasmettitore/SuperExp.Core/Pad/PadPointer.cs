namespace SuperExp.Core.Pad;

/// <summary>
/// Fa usare dal divano un programma pensato per il mouse. Decide soltanto: a leggere il controller e a muovere il puntatore ci pensa chi lo usa.
/// </summary>
/// <param name="on">Falso per i launcher che il controller lo leggono già: lì riceverebbero tutto due volte.</param>
public sealed class PadPointer(bool on, int screenHeight)
{
    private const double DeadZone = .2, StickThreshold = .6;
    private const double ScrollPerSecond = 1400, ScrollStep = 40;
    private const PadButtons Directions = PadButtons.Up | PadButtons.Down | PadButtons.Left | PadButtons.Right;
    private static readonly TimeSpan LongestStep = TimeSpan.FromMilliseconds(50), FirstRepeat = TimeSpan.FromMilliseconds(400), NextRepeat = TimeSpan.FromMilliseconds(110);

    // Null finché non si sa che cosa era già premuto: quello non conta.
    private PadButtons? _before;
    private DateTimeOffset _last, _repeatAt;
    private PadButtons _direction;
    private double _x, _y, _scroll;
    private bool _clicking;

    public bool On { get; private set; } = on;

    /// <summary>La tastiera, se è aperta.</summary>
    public ScreenKeyboard? Keyboard { get; private set; }

    public IReadOnlyList<PadAction> Update(PadState now, DateTimeOffset at)
    {
        var buttons = now.Buttons;
        if (Keyboard is not null && (buttons & Directions) == 0) buttons |= FromStick(now);
        var (before, seconds) = (_before, Math.Min((at - _last).TotalSeconds, LongestStep.TotalSeconds));
        (_before, _last) = (buttons, at);
        if (before is not { } held) return [];

        var pressed = buttons & ~held;
        if (pressed.HasFlag(PadButtons.LeftStick))
        {
            On = !On;
            if (!On) return Release(buttons);
        }
        if (!On) return [];

        var direction = Direction(buttons, pressed, at);
        var done = new List<PadAction>();
        if (Keyboard is { } keyboard) Write(keyboard, pressed, direction, done);
        else Point(now, buttons, held, pressed, direction, seconds, done);
        return done;
    }

    /// <summary>Davanti c'è altro: si lascia il mouse e si riparte da capo quando il launcher torna.</summary>
    public IReadOnlyList<PadAction> Release() => Release(null);

    private IReadOnlyList<PadAction> Release(PadButtons? held)
    {
        var clicking = _clicking;
        (_before, _clicking, _direction, Keyboard) = (held, false, 0, null);
        _x = _y = _scroll = 0;
        return clicking ? [new PadAction.Click(false)] : [];
    }

    private void Point(PadState now, PadButtons buttons, PadButtons held, PadButtons pressed, PadButtons direction, double seconds, List<PadAction> done)
    {
        var tilt = Math.Sqrt(now.LeftX * now.LeftX + now.LeftY * now.LeftY);
        // Lento vicino al centro, per i pulsanti piccoli; a fondo attraversa lo schermo in un secondo.
        var step = tilt > 0 ? Speed(tilt) / tilt * screenHeight * seconds : 0;
        (_x, _y) = (_x + now.LeftX * step, _y - now.LeftY * step);
        var (x, y) = ((int)_x, (int)_y);
        (_x, _y) = (_x - x, _y - y);
        if (x != 0 || y != 0) done.Add(new PadAction.Move(x, y));

        _scroll += Math.Sign(now.RightY) * Speed(Math.Abs(now.RightY)) * ScrollPerSecond * seconds;
        if (Math.Abs(_scroll) >= ScrollStep)
        {
            done.Add(new PadAction.Scroll((int)_scroll));
            _scroll -= (int)_scroll;
        }

        if (pressed.HasFlag(PadButtons.A)) { _clicking = true; done.Add(new PadAction.Click(true)); }
        else if (_clicking && held.HasFlag(PadButtons.A) && !buttons.HasFlag(PadButtons.A)) { _clicking = false; done.Add(new PadAction.Click(false)); }
        if (direction != 0) done.Add(new PadAction.Press(direction switch
        {
            PadButtons.Up => PadKey.Up, PadButtons.Down => PadKey.Down, PadButtons.Left => PadKey.Left, _ => PadKey.Right,
        }));
        if (pressed.HasFlag(PadButtons.B)) done.Add(new PadAction.Press(PadKey.Escape));
        if (pressed.HasFlag(PadButtons.Start)) done.Add(new PadAction.Press(PadKey.Enter));
        if (pressed.HasFlag(PadButtons.LeftShoulder)) done.Add(new PadAction.Back());
        if (pressed.HasFlag(PadButtons.Y) && !_clicking) Keyboard = new ScreenKeyboard();
    }

    private void Write(ScreenKeyboard keyboard, PadButtons pressed, PadButtons direction, List<PadAction> done)
    {
        if (direction != 0) keyboard.Move(direction);
        if (pressed.HasFlag(PadButtons.LeftShoulder)) keyboard.ToggleShift();
        if (pressed.HasFlag(PadButtons.RightShoulder)) keyboard.ToggleSymbols();
        if (pressed.HasFlag(PadButtons.A)) done.Add(new PadAction.Type(keyboard.Type()));
        if (pressed.HasFlag(PadButtons.Y)) done.Add(new PadAction.Type(' '));
        if (pressed.HasFlag(PadButtons.X)) done.Add(new PadAction.Press(PadKey.Backspace));
        if (pressed.HasFlag(PadButtons.Start)) done.Add(new PadAction.Press(PadKey.Enter));
        if (pressed.HasFlag(PadButtons.B)) Keyboard = null;
    }

    /// <summary>La direzione appena premuta, oppure quella tenuta quando è ora di ripeterla.</summary>
    private PadButtons Direction(PadButtons buttons, PadButtons pressed, DateTimeOffset at)
    {
        var fresh = First(pressed & Directions);
        if (fresh != 0)
        {
            (_direction, _repeatAt) = (fresh, at + FirstRepeat);
            return fresh;
        }
        if (!buttons.HasFlag(_direction)) _direction = 0;
        if (_direction == 0 || at < _repeatAt) return 0;
        _repeatAt = at + NextRepeat;
        return _direction;
    }

    private static PadButtons First(PadButtons buttons) => (PadButtons)((ushort)buttons & -(ushort)buttons);

    private static PadButtons FromStick(PadState now) =>
        Math.Max(Math.Abs(now.LeftX), Math.Abs(now.LeftY)) < StickThreshold ? 0
        : Math.Abs(now.LeftX) > Math.Abs(now.LeftY) ? now.LeftX > 0 ? PadButtons.Right : PadButtons.Left
        : now.LeftY > 0 ? PadButtons.Up : PadButtons.Down;

    private static double Speed(double tilt) => tilt <= DeadZone ? 0 : Math.Pow((Math.Min(tilt, 1) - DeadZone) / (1 - DeadZone), 2);
}
