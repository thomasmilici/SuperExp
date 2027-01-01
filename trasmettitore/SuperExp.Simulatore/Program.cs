using System.Net;
using SuperExp.Core.Apollo;
using SuperExp.Core.Steam;
using SuperExp.Core.Stores;
using SuperExp.Servizio;

// Uso: dotnet run --project SuperExp.Simulatore [-- --conferma]
// Con --conferma accetta da solo gli abbinamenti: utile nelle prove automatiche.
var autoConfirm = args.Contains("--conferma");
var data = Path.Combine(Path.GetTempPath(), "superexp-simulatore");
await using var host = await Host.StartAsync(new HostOptions(data, 47811, IPAddress.Any));
using var discovery = new Discovery(47811, "PC di prova", probe: host.Probe);
host.Tuner = new FakeTuner(host);

var now = DateTimeOffset.UtcNow;
List<CatalogEntry> games =
[
    Game(1, "Orbita Nord", "orbita", now.AddDays(-1), "Ripara la tua stazione, traccia rotte tra le lune e riporta a casa l’equipaggio prima che finisca l’ossigeno.", "Studio Perielio", "Avventura", "Simulazione", "12 mar 2024", 86),
    Game(2, "Valle d’Ombra", "valle", now.AddDays(-4), "Una valle, tre stagioni e un segreto sotto la montagna.", "Ferro Basso", "Avventura", "Indie", "3 ott 2023", 79),
    Game(3, "Ultima Curva", "curva", now.AddDays(-9), "Corse notturne su strade di montagna.", "Tornante", "Corse", "Sport", "20 giu 2025", null),
    Game(4, "Abissi", "abissi", null, "Scendi dove la luce non arriva.", "Batisfera", "Esplorazione", "Indie", "8 feb 2022", 91),
    Game(5, "Torre Nove", "torre", now.AddDays(-30), "Nove piani, nove regole.", "Mezzanino", "Rompicapo", "Strategia", "1 set 2024", 74),
    Game(6, "Lupo Bianco", "lupo", null, "Guida il branco attraverso l’inverno.", "Nevaio", "Azione", "Avventura", "15 nov 2025", 82),
    Game(7, "Ferro e Sale", "ferro", null, "Commerci, tempeste e porti lontani.", "Studio Perielio", "Strategia", "GDR", "27 apr 2021", null),
    new CatalogEntry("steam:8", "Faro Spento", null, new GameArtwork(null, null, null), null, "launcher:steam"),
];
host.Catalog.Replace(games);

host.Catalog.Launchers = [new("launcher:epic", "Epic Games", false), new("launcher:steam", "Steam", true), new("launcher:xbox", "Xbox e Game Pass", true)];

// Il catalogo: qualche gioco con la locandina, uno già sul PC e molti senza, come quando il negozio non risponde.
string[] covers = ["orbita", "valle", "curva", "abissi", "torre", "lupo", "ferro"];
string[] first = ["Terra", "Notte", "Vento", "Cenere", "Sale", "Ruggine", "Bruma", "Quarzo", "Brace", "Marea"], second = ["Alta", "Perduta", "di Vetro", "del Nord", "Silente", "Nera"];
host.Catalog.ReplaceStore([
    .. covers.Select((c, i) => new StoreGame($"negozio:xbox:{i}", games[i].Title + (i == 0 ? "" : " II"), "launcher:xbox", i == 0 ? "steam:1" : null, c, 7_503_421_440L * (i + 1), "Un gioco inventato, per provare il catalogo senza il negozio vero.")),
    .. first.SelectMany(a => second.Select(b => $"{a} {b}")).Select((t, i) => new StoreGame($"negozio:{(i % 3 == 0 ? "steam" : "xbox")}:{i + 100}", t, $"launcher:{(i % 3 == 0 ? "steam" : "xbox")}", null, null, 668_512_256L * (i + 1))),
]);
host.StoreArtwork = (game, _) => Task.FromResult(game.CoverUrl is { } art ? Path.Combine(AppContext.BaseDirectory, "giochi", art + ".png") : null);

// Il gioco finto resta aperto finché il ricevitore non chiede di chiuderlo.
host.CloseRequested += id => _ = Task.Run(async () =>
{
    Console.WriteLine($"Chiusura richiesta: {id}");
    await Task.Delay(1500);
    host.Launches.Running = null;
});
// Apollo finto: la prima volta Moonlight non ha ancora bussato, poi il codice va bene.
var knocks = 0;
host.PinRequested = (pin, device, _) =>
{
    Console.WriteLine($"Codice di Moonlight da {device}: {pin}");
    return Task.FromResult(++knocks % 2 == 0 ? PinOutcome.Accepted : PinOutcome.NotAskedYet);
};

// "Ferro e Sale" si toglie da qui, gli altri dal loro launcher. Dopo mezzo minuto torna, così la prova si può ripetere.
host.UninstallRequested += id => _ = Task.Run(async () =>
{
    Console.WriteLine($"Disinstallazione richiesta: {id}");
    await Task.Delay(1500);
    host.Catalog.Replace(games.Where(g => g.Id != id));
    await Task.Delay(30_000);
    host.Catalog.Replace(games);
});
host.SleepRequested += () => Console.WriteLine("Sospensione richiesta");

host.Pairing.Open();
Console.WriteLine($"PC di prova su {host.Address}");
string? shown = null;
while (true)
{
    await Task.Delay(200);
    if (host.Pairing.Pending is { } request && request.Id != shown)
    {
        shown = request.Id;
        Console.WriteLine($"{request.Name}: codice {request.Code}");
        if (autoConfirm) host.Pairing.Confirm(request.Id);
        else _ = Task.Run(() => { Console.WriteLine("Invio per confermare."); Console.ReadLine(); host.Pairing.Confirm(request.Id); });
    }
    if (host.Launches.Take() is { } game)
    {
        Console.WriteLine($"Avvio richiesto: {game.Id} {game.Game}");
        host.Launches.Running = game.Id;
        // Un launcher vero si lascia quando lo streaming finisce: qui basta aspettare un po'.
        if (game.Id.StartsWith("launcher:")) _ = Task.Run(async () => { await Task.Delay(8000); host.Launches.Running = null; });
    }
}

static CatalogEntry Game(int id, string title, string art, DateTimeOffset? played, string text, string studio, string genre, string genre2, string date, int? score)
{
    var file = Path.Combine(AppContext.BaseDirectory, "giochi", art + ".png");
    return new($"steam:{id}", title, played, new GameArtwork(file, art == "orbita" ? Path.Combine(AppContext.BaseDirectory, "giochi", "orbita-sfondo.png") : null, null),
        new GameInfo(text, [studio], [studio], [genre, genre2], date, score), "launcher:steam", Removable: id == 7);
}

/// <summary>Come Apollo: quando qualcosa cambia serve qualche secondo per ripartire.</summary>
sealed class FakeTuner(Host host) : IStreamTuner
{
    private StreamTuning _current = new();
    public bool IsPrepared => true;

    public async Task<TuningResult> ApplyAsync(StreamTuning tuning)
    {
        if (tuning == _current) return TuningResult.Applied;
        if (host.Launches.Running is not null) return TuningResult.Busy;
        Console.WriteLine($"Regolazioni: {tuning}");
        await Task.Delay(3000);
        _current = tuning;
        return TuningResult.Applied;
    }
}
