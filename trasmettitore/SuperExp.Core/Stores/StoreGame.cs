namespace SuperExp.Core.Stores;

/// <summary>Gioco che si può installare, come lo descrive il suo negozio.</summary>
/// <param name="Id">Comincia sempre con "negozio:", così non si confonde con un gioco già sul PC.</param>
/// <param name="Launcher">Il launcher che lo installa.</param>
/// <param name="Game">Identificativo che avrà nella libreria una volta installato, se si conosce.</param>
/// <param name="Size">Byte da scaricare.</param>
public sealed record StoreGame(string Id, string Title, string Launcher, string? Game, string? CoverUrl = null, long? Size = null, string? Description = null)
{
    public const string Prefix = "negozio";
}
