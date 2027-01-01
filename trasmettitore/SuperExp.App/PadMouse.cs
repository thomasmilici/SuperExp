using System.Runtime.InteropServices;
using SuperExp.Core.Pad;

namespace SuperExp.App;

/// <summary>
/// Puntatore e tastiera mossi dal controller, per i launcher sulla TV. Lavora solo mentre è acceso da chi conduce la sessione,
/// quindi mai sul desktop e mai dentro un gioco. Da usare nel thread della finestra.
/// </summary>
internal sealed partial class PadMouse : IDisposable
{
    private const int Slots = 4;
    private static readonly TimeSpan LookForPads = TimeSpan.FromSeconds(1);

    private readonly PadPointer _pad;
    private readonly KeyboardForm _keyboard = new();
    private readonly System.Windows.Forms.Timer _timer = new() { Interval = 10 };
    private readonly bool[] _connected = new bool[Slots];
    private DateTimeOffset _looked;
    private bool _active, _failed, _placed;

    public PadMouse(bool usesPad)
    {
        _pad = new PadPointer(!usesPad, Screen.PrimaryScreen!.Bounds.Height);
        _timer.Tick += (_, _) => Tick();
    }

    /// <summary>Vero solo mentre davanti c'è il launcher e qualcuno guarda dalla TV.</summary>
    public bool Active
    {
        set
        {
            if (value == _active) return;
            _active = value;
            if (value)
            {
                // Con lo schermo virtuale di Apollo il puntatore può essere rimasto su un altro schermo.
                var screen = Screen.PrimaryScreen!.Bounds;
                if (!_placed) Cursor.Position = new Point(screen.Left + screen.Width / 2, screen.Top + screen.Height / 2);
                _placed = true;
                _timer.Start();
            }
            else
            {
                _timer.Stop();
                Do(_pad.Release());
                _keyboard.Show(null);
            }
        }
    }

    public void Dispose()
    {
        Active = false;
        _timer.Dispose();
        _keyboard.Dispose();
    }

    private void Tick()
    {
        var now = DateTimeOffset.UtcNow;
        Do(_pad.Update(Read(now), now));
        _keyboard.Show(_pad.Keyboard);
    }

    private void Do(IReadOnlyList<PadAction> actions)
    {
        foreach (var action in actions)
        {
            var sent = action switch
            {
                PadAction.Move move => MoveBy(move.X, move.Y),
                PadAction.Click click => Send(new Input { Kind = 0, MouseFlags = click.Down ? 0x0002u : 0x0004u }),
                PadAction.Scroll scroll => Send(new Input { Kind = 0, MouseData = scroll.Amount, MouseFlags = 0x0800 }),
                PadAction.Back => Send(new Input { Kind = 0, MouseData = 1, MouseFlags = 0x0080 }, new Input { Kind = 0, MouseData = 1, MouseFlags = 0x0100 }),
                PadAction.Press press => Send(new Input { Kind = 1, Key = (ushort)press.Key }, new Input { Kind = 1, Key = (ushort)press.Key, KeyFlags = 0x2 }),
                PadAction.Type type => Send(new Input { Kind = 1, Character = type.Character, KeyFlags = 0x4 }, new Input { Kind = 1, Character = type.Character, KeyFlags = 0x4 | 0x2 }),
                _ => true,
            };
            // Windows lo vieta verso i programmi aperti come amministratore. Mai scrivere che cosa: può essere una password.
            if (!sent && !_failed) Log.Write("Windows non accetta il controller in questa finestra.");
            _failed = !sent;
        }
    }

    // Uno spostamento relativo passerebbe per l'accelerazione del mouse scelta in Windows.
    private static bool MoveBy(int x, int y) => GetCursorPos(out var at) && SetCursorPos(at.X + x, at.Y + y);

    private static bool Send(params Input[] inputs) => SendInput((uint)inputs.Length, inputs, Marshal.SizeOf<Input>()) == inputs.Length;

    /// <summary>Tutti i controller insieme: non si sa quale tenga chi guarda la TV.</summary>
    private PadState Read(DateTimeOffset now)
    {
        // Chiedere di un controller che non c'è è lento: si fa di rado.
        var look = now - _looked >= LookForPads;
        if (look) _looked = now;
        PadButtons buttons = 0;
        double x = 0, y = 0, scroll = 0;
        for (var i = 0; i < Slots; i++)
        {
            if (!_connected[i] && !look) continue;
            _connected[i] = XInputGetState((uint)i, out var state) == 0;
            if (!_connected[i]) continue;
            buttons |= (PadButtons)state.Buttons;
            (x, y, scroll) = (Stronger(x, state.LeftX), Stronger(y, state.LeftY), Stronger(scroll, state.RightY));
        }
        return new PadState(buttons, x, y, scroll);

        static double Stronger(double one, short other) => Math.Abs(other / 32768.0) > Math.Abs(one) ? other / 32768.0 : one;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct XInputState
    {
        public uint Packet;
        public ushort Buttons;
        public byte LeftTrigger, RightTrigger;
        public short LeftX, LeftY, RightX, RightY;
    }

    // INPUT a 64 bit: la parte del mouse e quella della tastiera occupano lo stesso spazio.
    [StructLayout(LayoutKind.Explicit, Size = 40)]
    private struct Input
    {
        [FieldOffset(0)] public uint Kind;
        [FieldOffset(16)] public int MouseData;
        [FieldOffset(20)] public uint MouseFlags;
        [FieldOffset(8)] public ushort Key;
        [FieldOffset(10)] public ushort Character;
        [FieldOffset(12)] public uint KeyFlags;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct Place { public int X, Y; }

    [LibraryImport("xinput1_4.dll")] private static partial uint XInputGetState(uint index, out XInputState state);
    [LibraryImport("user32.dll")] private static partial uint SendInput(uint count, [In] Input[] inputs, int size);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool GetCursorPos(out Place place);
    [LibraryImport("user32.dll")] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool SetCursorPos(int x, int y);
}
