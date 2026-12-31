namespace SuperExp.Core.Sessions;

/// <summary>
/// Windows non dà il primo piano a un programma che nessuno ha aperto dalla scrivania: il gioco parte ma resta dietro
/// alla finestra che c'era prima. Quando la TV aspetta, tocca a SuperExp portarlo avanti.
/// </summary>
public sealed class RaiseRule
{
    private static readonly TimeSpan Pause = TimeSpan.FromSeconds(1);

    private DateTimeOffset? _last;

    /// <param name="covered">La copertura è dovuta: qualcuno guarda dalla TV.</param>
    /// <param name="behind">Il gioco ha già la sua finestra, ma davanti ce n'è un'altra.</param>
    public bool Raises(DateTimeOffset now, bool covered, bool behind)
    {
        if (!covered || !behind || now - _last < Pause) return false;
        _last = now;
        return true;
    }
}
