namespace SuperExp.Core.Pad;

/// <summary>Tasti del controller, con i valori di XInput.</summary>
[Flags]
public enum PadButtons : ushort
{
    Up = 0x1, Down = 0x2, Left = 0x4, Right = 0x8, Start = 0x10, View = 0x20, LeftStick = 0x40, RightStick = 0x80,
    LeftShoulder = 0x100, RightShoulder = 0x200, A = 0x1000, B = 0x2000, X = 0x4000, Y = 0x8000,
}

/// <summary>Il controller in un istante. Le levette vanno da -1 a 1, e in alto sono positive.</summary>
public readonly record struct PadState(PadButtons Buttons, double LeftX, double LeftY, double RightY);

/// <summary>Tasti speciali, con i codici di Windows.</summary>
public enum PadKey : ushort { Backspace = 0x08, Enter = 0x0D, Escape = 0x1B, Left = 0x25, Up = 0x26, Right = 0x27, Down = 0x28 }

/// <summary>Che cosa fare sul PC per conto di chi tiene il controller.</summary>
public abstract record PadAction
{
    public sealed record Move(int X, int Y) : PadAction;
    public sealed record Click(bool Down) : PadAction;
    public sealed record Back : PadAction;
    public sealed record Scroll(int Amount) : PadAction;
    public sealed record Press(PadKey Key) : PadAction;
    public sealed record Type(char Character) : PadAction;
}
