using SuperExp.Core.Sessions;

namespace SuperExp.Core.Tests;

public sealed class PlayHistoryTests : IDisposable
{
    private readonly string _file = Path.Combine(Path.GetTempPath(), Guid.NewGuid() + ".json");
    private static readonly DateTimeOffset Monday = new(2026, 1, 5, 20, 0, 0, TimeSpan.Zero);
    public void Dispose() => File.Delete(_file);

    [Fact]
    public void Ricorda_le_partite_anche_dopo_un_riavvio()
    {
        new PlayHistory(_file).Played("xbox:gioco", Monday);
        Assert.Equal(Monday, new PlayHistory(_file).LastPlayed("xbox:gioco", null));
    }

    [Fact]
    public void Tra_i_due_vale_il_momento_piu_recente()
    {
        var history = new PlayHistory(_file);
        history.Played("steam:1", Monday);
        Assert.Equal(Monday.AddDays(1), history.LastPlayed("steam:1", Monday.AddDays(1)));
        Assert.Equal(Monday, history.LastPlayed("steam:1", Monday.AddDays(-1)));
    }

    [Fact]
    public void Senza_partite_vale_quello_che_dice_il_launcher()
    {
        Assert.Null(new PlayHistory(_file).LastPlayed("steam:1", null));
        Assert.Equal(Monday, new PlayHistory(_file).LastPlayed("steam:1", Monday));
    }
}
