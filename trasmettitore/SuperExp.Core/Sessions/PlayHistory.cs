namespace SuperExp.Core.Sessions;

/// <summary>Quando si è giocato con SuperExp. Serve soprattutto ai giochi il cui launcher non lo dice.</summary>
public sealed class PlayHistory(string file)
{
    private readonly Dictionary<string, DateTimeOffset> _played = JsonFile.Read<Dictionary<string, DateTimeOffset>>(file);
    private readonly Lock _lock = new();

    public void Played(string id, DateTimeOffset at)
    {
        lock (_lock)
        {
            _played[id] = at;
            JsonFile.Write(file, _played);
        }
    }

    public DateTimeOffset? LastPlayed(string id, DateTimeOffset? fromLauncher)
    {
        lock (_lock)
            return !_played.TryGetValue(id, out var here) ? fromLauncher : fromLauncher > here ? fromLauncher : here;
    }
}
