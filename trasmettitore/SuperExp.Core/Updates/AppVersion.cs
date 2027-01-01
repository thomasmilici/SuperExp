using System.Text.RegularExpressions;

namespace SuperExp.Core.Updates;

/// <summary>Numero di versione, per esempio 0.1.0 oppure 0.1.0-prova.5. La definitiva viene dopo tutte le sue prove.</summary>
internal sealed partial record AppVersion(string Text, int Major, int Minor, int Patch, string Trial) : IComparable<AppVersion>
{
    public bool IsTrial => Trial.Length > 0;

    public static AppVersion? Parse(string text) => Shape().Match(text) is { Success: true } m
        ? new AppVersion(text, int.Parse(m.Groups[1].Value), int.Parse(m.Groups[2].Value), int.Parse(m.Groups[3].Value), m.Groups[4].Value)
        : null;

    public int CompareTo(AppVersion? other)
    {
        if (other is null) return 1;
        var numbers = (Major, Minor, Patch).CompareTo((other.Major, other.Minor, other.Patch));
        if (numbers != 0) return numbers;
        return IsTrial && other.IsTrial ? CompareTrials(Trial.Split('.'), other.Trial.Split('.')) : other.IsTrial.CompareTo(IsTrial);
    }

    // Pezzo per pezzo: prova.10 viene dopo prova.9, e prova.3.1 dopo prova.3.
    private static int CompareTrials(string[] a, string[] b)
    {
        foreach (var (x, y) in a.Zip(b))
        {
            var difference = int.TryParse(x, out var m) && int.TryParse(y, out var n) ? m.CompareTo(n) : string.CompareOrdinal(x, y);
            if (difference != 0) return difference;
        }
        return a.Length.CompareTo(b.Length);
    }

    [GeneratedRegex(@"\A(\d{1,6})\.(\d{1,6})\.(\d{1,6})(?:-([0-9A-Za-z.]{1,40}))?\z")]
    private static partial Regex Shape();
}
