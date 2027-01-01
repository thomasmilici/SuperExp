using SuperExp.Core.Apollo;

namespace SuperExp.Servizio;

public enum TuningResult
{
    /// <summary>Il PC segue queste scelte, da adesso o già da prima.</summary>
    Applied,
    /// <summary>Manca la preparazione del PC, che chiede il permesso di amministratore.</summary>
    NotPrepared,
    /// <summary>C'è un gioco aperto o qualcuno che guarda: Apollo non si può riavviare adesso.</summary>
    Busy,
    Failed,
}

/// <summary>Chi sa cambiare le impostazioni del programma di streaming su questo PC.</summary>
public interface IStreamTuner
{
    /// <summary>Il PC può cambiare le impostazioni.</summary>
    bool IsPrepared { get; }

    /// <summary>Applica le scelte e torna quando lo streaming è di nuovo pronto. Se non c'è nulla da cambiare torna subito.</summary>
    Task<TuningResult> ApplyAsync(StreamTuning tuning);
}
