namespace SuperExp.Servizio;

public enum LaunchResult { Reserved, UnknownGame, OtherGameRunning }

/// <summary>
/// Il ricevitore prenota un gioco, poi apre lo streaming; Apollo lancia il ponte, che ritira la prenotazione.
/// Così ad Apollo basta una sola voce e dalla rete non arriva mai un comando.
/// </summary>
public sealed class LaunchDesk(Catalog catalog, Func<DateTimeOffset>? clock = null)
{
    private static readonly TimeSpan Validity = TimeSpan.FromMinutes(1);

    private readonly Func<DateTimeOffset> _clock = clock ?? (() => DateTimeOffset.UtcNow);
    private readonly Lock _lock = new();
    private (string Id, DateTimeOffset At)? _reserved;
    private string? _running;

    /// <summary>Gioco aperto sul PC, comunicato dal ponte.</summary>
    public string? Running
    {
        get { lock (_lock) return _running; }
        set { lock (_lock) _running = value; }
    }

    public LaunchResult Reserve(string id)
    {
        lock (_lock)
        {
            if (catalog.Library.Games.All(g => g.Id != id)) return LaunchResult.UnknownGame;
            if (_running is not null && _running != id) return LaunchResult.OtherGameRunning;
            _reserved = (id, _clock());
            return LaunchResult.Reserved;
        }
    }

    public string? Take()
    {
        lock (_lock)
        {
            var reserved = _reserved;
            _reserved = null;
            return reserved is { } r && _clock() - r.At < Validity ? r.Id : null;
        }
    }
}
