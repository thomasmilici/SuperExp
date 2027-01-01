namespace SuperExp.Core.Pad;

/// <summary>Tastiera su schermo. Quella di Windows non si può usare da qui: accetta solo un mouse vero.</summary>
public sealed class ScreenKeyboard
{
    private static readonly string[] Letters = ["1234567890", "qwertyuiop", "asdfghjkl@", "zxcvbnm._-"];
    private static readonly string[] Symbols = ["1234567890", "!\"#$%&/()=", "?'^*+[]{}<", ">;:,\\|~`-_"];

    public static IReadOnlyList<string> Keys(bool shift, bool symbols) => symbols ? Symbols : shift ? [.. Letters.Select(r => r.ToUpperInvariant())] : Letters;

    public int Row { get; private set; } = 2;
    public int Column { get; private set; } = 4;
    public bool Shift { get; private set; }
    public bool ShowsSymbols { get; private set; }

    public IReadOnlyList<string> Rows => Keys(Shift, ShowsSymbols);

    internal void Move(PadButtons direction)
    {
        var rows = Rows;
        Row = (Row + rows.Count + (direction == PadButtons.Down ? 1 : direction == PadButtons.Up ? -1 : 0)) % rows.Count;
        Column = (Column + rows[Row].Length + (direction == PadButtons.Right ? 1 : direction == PadButtons.Left ? -1 : 0)) % rows[Row].Length;
    }

    internal char Type()
    {
        var typed = Rows[Row][Column];
        Shift = false;
        return typed;
    }

    internal void ToggleShift() => (Shift, ShowsSymbols) = (!Shift, false);
    internal void ToggleSymbols() => (Shift, ShowsSymbols) = (false, !ShowsSymbols);
}
