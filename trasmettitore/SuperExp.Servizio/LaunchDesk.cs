namespace SuperExp.Servizio;

public enum LaunchResult { Reserved, UnknownGame, OtherGameRunning }

/// <summary>Che cosa aprire.</summary>
/// <param name="Id">Un gioco, oppure un launcher.</param>
/// <param name="Game">Con un launcher, il gioco di cui aprire la pagina: della libreria per toglierlo, del catalogo per installarlo.</param>
public sealed record Reservation(string Id, string? Game);

/// <summary>
/// Il ricevitore prenota un gioco, poi apre lo streaming; Apollo lancia il ponte, che ritira la prenotazione.
/// Così ad Apollo basta una sola voce e dalla rete non arriva mai un comando.
/// </summary>
public sealed class LaunchDesk(Catalog catalog, Func<DateTimeOffset>? clock = null)
{
    private static readonly TimeSpan Validity = TimeSpan.FromMinutes(1);

    private readonly Func<DateTimeOffset> _clock = clock ?? (() => DateTimeOffset.UtcNow);
    private readonly Lock _lock = new();
    private (Reservation What, DateTimeOffset At)? _reserved;
    private string? _running;

    /// <summary>Gioco o launcher aperto sul PC, comunicato dal ponte.</summary>
    public string? Running
    {
        get { lock (_lock) return _running; }
        set { lock (_lock) _running = value; }
    }

    public LaunchResult Reserve(string id, string? game = null)
    {
        lock (_lock)
        {
            if (!(IsGame(id) && game is null) && !(catalog.Launchers.Any(l => l.Id == id) && (game is null || IsGame(game) || catalog.Store.Games.Any(g => g.Id == game && g.Launcher == id)))) return LaunchResult.UnknownGame;
            if (_running is not null && _running != id) return LaunchResult.OtherGameRunning;
            _reserved = (new Reservation(id, game), _clock());
            return LaunchResult.Reserved;
        }
    }

    public Reservation? Take()
    {
        lock (_lock)
        {
            var reserved = _reserved;
            _reserved = null;
            return reserved is { } r && _clock() - r.At < Validity ? r.What : null;
        }
    }

    private bool IsGame(string id) => catalog.Library.Games.Any(g => g.Id == id);
}
