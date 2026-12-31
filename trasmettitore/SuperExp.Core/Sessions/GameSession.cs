namespace SuperExp.Core.Sessions;

public enum SessionState { Starting, NeedsAttention, Ready, Exited }

/// <param name="GameRunning">Esiste almeno un processo dalla cartella del gioco.</param>
/// <param name="GameInFront">La finestra in primo piano appartiene al gioco.</param>
public readonly record struct SessionSample(DateTimeOffset At, bool GameRunning, bool GameInFront);

/// <summary>Decide quando un gioco è partito, pronto o chiuso, a partire da osservazioni periodiche.</summary>
public sealed class GameSession(DateTimeOffset startedAt)
{
    public static readonly TimeSpan AttentionAfter = TimeSpan.FromSeconds(120);
    // Prima di comparire molti giochi passano da un launcher proprio: la pausa concessa è più lunga.
    public static readonly TimeSpan GraceBeforeReady = TimeSpan.FromSeconds(10);
    public static readonly TimeSpan GraceAfterReady = TimeSpan.FromSeconds(3);

    private bool _seen;
    private DateTimeOffset? _missingSince;

    public SessionState State { get; private set; } = SessionState.Starting;

    public SessionState Update(SessionSample sample)
    {
        if (State == SessionState.Exited) return State;

        if (sample.GameRunning)
        {
            _seen = true;
            _missingSince = null;
            if (sample.GameInFront) return State = SessionState.Ready;
        }
        else if (_seen)
        {
            _missingSince ??= sample.At;
            var grace = State == SessionState.Ready ? GraceAfterReady : GraceBeforeReady;
            if (sample.At - _missingSince >= grace) return State = SessionState.Exited;
        }

        if (State == SessionState.Starting && sample.At - startedAt >= AttentionAfter)
            State = SessionState.NeedsAttention;
        return State;
    }
}
