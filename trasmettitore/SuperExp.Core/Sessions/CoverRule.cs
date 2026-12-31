namespace SuperExp.Core.Sessions;

/// <summary>
/// La copertura nasconde il desktop a chi guarda la TV. Se la TV si scollega e il gioco resta aperto,
/// chi si siede alla scrivania deve ritrovare il proprio PC.
/// </summary>
public sealed class CoverRule(DateTimeOffset startedAt)
{
    private static readonly TimeSpan WaitForStream = TimeSpan.FromSeconds(60);
    private static readonly TimeSpan ShortDrop = TimeSpan.FromSeconds(3);

    private DateTimeOffset? _lastStream;

    public bool Covers(DateTimeOffset now, bool streaming)
    {
        if (streaming) _lastStream = now;
        return _lastStream is { } last ? now - last < ShortDrop : now - startedAt < WaitForStream;
    }
}
