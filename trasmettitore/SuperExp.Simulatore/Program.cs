using System.Net;
using SuperExp.Core.Steam;
using SuperExp.Servizio;

// Uso: dotnet run --project SuperExp.Simulatore [-- --conferma]
// Con --conferma accetta da solo gli abbinamenti: utile nelle prove automatiche.
var autoConfirm = args.Contains("--conferma");
var data = Path.Combine(Path.GetTempPath(), "superexp-simulatore");
await using var host = await Host.StartAsync(new HostOptions(data, 47811, IPAddress.Any));
using var discovery = new Discovery(47811, "PC di prova");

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

// Il gioco finto resta aperto finché il ricevitore non chiede di chiuderlo.
host.CloseRequested += id => _ = Task.Run(async () =>
{
    Console.WriteLine($"Chiusura richiesta: {id}");
    await Task.Delay(1500);
    host.Launches.Running = null;
});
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
