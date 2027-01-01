using System.Globalization;

namespace SuperExp.Core;

/// <summary>Date dei negozi scritte come le scrive Steam in italiano, per esempio "18 apr 2011".</summary>
internal static class StoreDate
{
    private static readonly string[] Months = ["gen", "feb", "mar", "apr", "mag", "giu", "lug", "ago", "set", "ott", "nov", "dic"];

    // Chi pubblica usa date come il 9998 per dire "non lo so".
    public static string? Write(string? text) =>
        DateTimeOffset.TryParse(text, CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var date) && date.Year is > 1970 and < 2100
            ? $"{date.Day} {Months[date.Month - 1]} {date.Year}" : null;
}
