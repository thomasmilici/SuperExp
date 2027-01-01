namespace SuperExp.Core;

internal static class GameTitle
{
    /// <summary>Solo lettere e cifre: due negozi scrivono lo stesso titolo con segni e maiuscole diversi.</summary>
    public static string Letters(string title) => string.Concat(title.Where(char.IsLetterOrDigit)).ToUpperInvariant();
}
