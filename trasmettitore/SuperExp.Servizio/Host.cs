using System.Net;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Hosting.Server;
using Microsoft.AspNetCore.Hosting.Server.Features;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using SuperExp.Core.Apollo;
using SuperExp.Core.Stores;

namespace SuperExp.Servizio;

/// <param name="DataFolder">Cartella dell'utente con certificato e dispositivi abbinati.</param>
public sealed record HostOptions(string DataFolder, int Port, IPAddress Address);

/// <summary>Servizio in HTTPS a cui si collegano i ricevitori.</summary>
public sealed class Host : IAsyncDisposable
{
    public const int Protocol = 1;

    private readonly WebApplication _app;

    public Catalog Catalog { get; } = new();
    public LaunchDesk Launches { get; }
    public DeviceRegistry Devices { get; }
    public Pairing Pairing { get; }
    public NetworkProbe Probe { get; } = new();
    /// <summary>Senza, questo PC dice ai ricevitori che non può cambiare le impostazioni dello streaming.</summary>
    public IStreamTuner? Tuner { get; set; }
    /// <summary>Impronta SHA-256 del certificato: il ricevitore accetta solo questa.</summary>
    public byte[] Fingerprint { get; }
    public Uri Address => new(_app.Services.GetRequiredService<IServer>().Features.Get<IServerAddressesFeature>()!.Addresses.Single());

    /// <summary>Un ricevitore chiede di chiudere il gioco aperto. Chi ascolta deve tornare subito.</summary>
    public event Action<string>? CloseRequested;
    /// <summary>Un ricevitore chiede di disinstallare un gioco, già confermato da chi gioca. Chi ascolta deve tornare subito.</summary>
    public event Action<string>? UninstallRequested;
    /// <summary>Un ricevitore chiede di sospendere il PC. Chi ascolta deve lasciare il tempo di rispondere.</summary>
    public event Action? SleepRequested;

    /// <summary>Consegna ad Apollo il codice di Moonlight: codice, nome del dispositivo, annullamento.</summary>
    public Func<string, string, CancellationToken, Task<PinOutcome>> PinRequested { get; set; } = (_, _, _) => Task.FromResult(PinOutcome.Unavailable);

    /// <summary>Procura la locandina di un gioco del catalogo, e ne dà il percorso.</summary>
    public Func<StoreGame, CancellationToken, Task<string?>>? StoreArtwork { get; set; }

    private Host(HostOptions options)
    {
        Directory.CreateDirectory(options.DataFolder);
        var certificate = LoadOrCreate(Path.Combine(options.DataFolder, "certificato.pfx"));
        Fingerprint = SHA256.HashData(certificate.RawData);
        Devices = new DeviceRegistry(Path.Combine(options.DataFolder, "dispositivi.json"));
        Pairing = new Pairing(Fingerprint, Devices);
        Launches = new LaunchDesk(Catalog);

        var builder = WebApplication.CreateSlimBuilder();
        builder.Logging.ClearProviders();
        builder.WebHost.UseKestrelHttpsConfiguration();
        builder.WebHost.ConfigureKestrel(k =>
        {
            k.AddServerHeader = false;
            k.Limits.MaxRequestBodySize = 64 * 1024;
            k.Listen(options.Address, options.Port, l => l.UseHttps(certificate));
        });
        _app = builder.Build();
        _app.Use(Guard);
        Map(_app);
    }

    public static async Task<Host> StartAsync(HostOptions options)
    {
        var host = new Host(options);
        await host._app.StartAsync();
        return host;
    }

    public ValueTask DisposeAsync() => _app.DisposeAsync();

    // Tutto è chiuso tranne ciò che serve per presentarsi e abbinarsi.
    private Task Guard(HttpContext context, RequestDelegate next)
    {
        if (!HomeNetwork.Contains(context.Connection.RemoteIpAddress))
        {
            context.Abort();
            return Task.CompletedTask;
        }
        var path = context.Request.Path;
        if (path == "/v1/health" || path.StartsWithSegments("/v1/pair")
            || Caller(context) is not null)
            return next(context);
        return TypedResults.Json(new Problem("unauthorized", "Dispositivo non abbinato."), statusCode: 401).ExecuteAsync(context);
    }

    private Device? Caller(HttpContext context)
    {
        var bearer = context.Request.Headers.Authorization.ToString();
        return bearer.StartsWith("Bearer ", StringComparison.Ordinal) ? Devices.Find(bearer["Bearer ".Length..]) : null;
    }

    private void Map(WebApplication app)
    {
        // Il nome è lo stesso che dà la ricerca sulla rete: serve a chi arriva qui senza passare da lì.
        app.MapGet("/v1/health", () => new { app = "superexp", protocol = Protocol, name = Environment.MachineName });

        app.MapPost("/v1/pair/start", Results<Ok<PairingStart>, JsonHttpResult<Problem>> (PairStart body) =>
            Pairing.Start(body.Name, body.Commitment) is { } start
                ? TypedResults.Ok(start)
                : TypedResults.Json(new Problem("pairing_closed", "Apri \"Aggiungi un dispositivo\" sul PC e riprova."), statusCode: 409));
        app.MapPost("/v1/pair/reveal", Results<NoContent, JsonHttpResult<Problem>> (PairReveal body) =>
            Pairing.Reveal(body.Id, body.Nonce) ? TypedResults.NoContent() : PairingFailed());
        app.MapPost("/v1/pair/collect", Results<Ok<PairToken>, Accepted, JsonHttpResult<Problem>> (PairCollect body) =>
            Pairing.Collect(body.Id) is { } token ? TypedResults.Ok(new PairToken(token))
            : Pairing.IsWaiting(body.Id) ? TypedResults.Accepted((string?)null)
            : PairingFailed());

        app.MapPost("/v1/library/sync", (SyncRequest body) =>
        {
            var library = Catalog.Library;
            return new { revision = library.Revision, games = body.Revision == library.Revision ? null : library.Games };
        });
        app.MapGet("/v1/status", () => new { running = Launches.Running });
        app.MapGet("/v1/launchers", () => new { launchers = Catalog.Launchers });
        app.MapPost("/v1/store/sync", (SyncRequest body) =>
        {
            var store = Catalog.Store;
            return new { revision = store.Revision, games = body.Revision == store.Revision ? null : store.Games };
        });
        app.MapGet("/v1/store/artwork/{name}", async Task<Results<PhysicalFileHttpResult, NotFound>> (string name, CancellationToken cancel) =>
            Catalog.StoreGameOf(name) is { } game && StoreArtwork is { } find && await find(game, cancel) is { } file ? Picture(file) : TypedResults.NotFound());
        app.MapPost("/v1/launch", Results<NoContent, JsonHttpResult<Problem>> (LaunchRequest body) => Launches.Reserve(body.Id, body.Game) switch
        {
            LaunchResult.Reserved => TypedResults.NoContent(),
            LaunchResult.OtherGameRunning => Busy(),
            _ => Unknown(),
        });
        app.MapPost("/v1/close", Results<NoContent, JsonHttpResult<Problem>> (GameRequest body) =>
        {
            var running = Launches.Running;
            if (running is not null && running != body.Id)
                return Busy();
            if (running is not null) CloseRequested?.Invoke(running);
            return TypedResults.NoContent();
        });
        app.MapPost("/v1/uninstall", Results<NoContent, JsonHttpResult<Problem>> (GameRequest body) =>
        {
            if (!Catalog.Library.Games.Any(g => g.Id == body.Id && g.Removable)) return Unknown();
            if (Launches.Running == body.Id) return TypedResults.Json(new Problem("already_running", "Il gioco è aperto: chiudilo e riprova."), statusCode: 409);
            UninstallRequested?.Invoke(body.Id);
            return TypedResults.NoContent();
        });
        app.MapPost("/v1/sleep", () =>
        {
            SleepRequested?.Invoke();
            return TypedResults.NoContent();
        });
        // 202: Moonlight non ha ancora bussato ad Apollo, il ricevitore riprova tra poco.
        app.MapPost("/v1/stream/pair", async Task<Results<NoContent, Accepted, JsonHttpResult<Problem>>> (StreamPair body, HttpContext context) =>
        {
            if (body.Pin is not { Length: 4 } pin || !pin.All(char.IsAsciiDigit))
                return TypedResults.Json(new Problem("bad_pin", "Il codice di Moonlight non è valido."), statusCode: 400);
            return await PinRequested(pin, Caller(context)!.Name, context.RequestAborted) switch
            {
                PinOutcome.Accepted => TypedResults.NoContent(),
                PinOutcome.NotAskedYet => TypedResults.Accepted((string?)null),
                PinOutcome.NeedsPassword => TypedResults.Json(new Problem("apollo_password", "Apri SuperExp sul PC: ti chiede la password di Apollo, e se non la ricordi ne crea una nuova. Poi riprova da qui."), statusCode: 409),
                _ => TypedResults.Json(new Problem("stream_unavailable", "Apollo non risponde. Sul PC apri SuperExp e controlla \"Questo PC\"."), statusCode: 409),
            };
        });
        app.MapGet("/v1/stream/tuning", () => new { prepared = Tuner?.IsPrepared ?? false });
        app.MapPost("/v1/stream/tuning", async Task<Results<NoContent, JsonHttpResult<Problem>>> (TuningRequest body) =>
        {
            if (!body.TryRead(out var tuning))
                return TypedResults.Json(new Problem("bad_tuning", "Questa regolazione non esiste su questo PC."), statusCode: 400);
            // Con un gioco aperto Apollo non si riavvia: lo schermo su cui gira sparirebbe.
            var result = Tuner is null ? TuningResult.NotPrepared : await Tuner.ApplyAsync(tuning);
            return result switch
            {
                TuningResult.Applied => TypedResults.NoContent(),
                TuningResult.Busy => TypedResults.Json(new Problem("pc_in_use", "C’è un gioco aperto: le regolazioni del PC valgono dal prossimo."), statusCode: 409),
                TuningResult.NotPrepared => TypedResults.Json(new Problem("not_prepared", "Apri SuperExp sul PC e scegli \"Attiva le regolazioni\"."), statusCode: 409),
                _ => TypedResults.Json(new Problem("tuning_failed", "Apollo non ha accettato le regolazioni. Restano quelle di prima."), statusCode: 502),
            };
        });
        app.MapPost("/v1/network/probe", Results<Ok<ProbeTicket>, JsonHttpResult<Problem>> (ProbeRequest body, HttpContext context) =>
            body.Mbps is >= 1 and <= NetworkProbe.MaxMbps
                ? TypedResults.Ok(new ProbeTicket(Probe.Grant(context.Connection.RemoteIpAddress!, body.Mbps)))
                : TypedResults.Json(new Problem("bad_speed", "Velocità non prevista."), statusCode: 400));
        app.MapGet("/v1/artwork/{hash}", Results<PhysicalFileHttpResult, NotFound> (string hash) =>
            Catalog.FileOf(hash) is { } file && File.Exists(file)
                ? Picture(file)
                : TypedResults.NotFound());
    }

    private static PhysicalFileHttpResult Picture(string file) =>
        TypedResults.PhysicalFile(file, file.EndsWith(".png", StringComparison.OrdinalIgnoreCase) ? "image/png" : "image/jpeg");

    private JsonHttpResult<Problem> Busy() => TypedResults.Json(new Problem("already_running",
        Catalog.Launchers.Any(l => l.Id == Launches.Running) ? "Sul PC è aperto un launcher." : "Sul PC è aperto un altro gioco."), statusCode: 409);

    private static JsonHttpResult<Problem> Unknown() => TypedResults.Json(new Problem("unknown_game", "Non c’è più sul PC."), statusCode: 404);

    private static JsonHttpResult<Problem> PairingFailed() =>
        TypedResults.Json(new Problem("pairing_failed", "Abbinamento annullato o scaduto. Riprova."), statusCode: 410);

    private static X509Certificate2 LoadOrCreate(string file)
    {
        if (!File.Exists(file))
        {
            using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
            var request = new CertificateRequest("CN=SuperExp", key, HashAlgorithmName.SHA256);
            using var created = request.CreateSelfSigned(DateTimeOffset.UtcNow.AddDays(-1), DateTimeOffset.UtcNow.AddYears(20));
            var options = new FileStreamOptions { Mode = FileMode.CreateNew, Access = FileAccess.Write };
            // Su Windows la cartella dell'utente è già riservata a lui.
            if (!OperatingSystem.IsWindows()) options.UnixCreateMode = UnixFileMode.UserRead | UnixFileMode.UserWrite;
            using var stream = new FileStream(file, options);
            stream.Write(created.Export(X509ContentType.Pfx));
        }
        return X509CertificateLoader.LoadPkcs12FromFile(file, null);
    }

    private sealed record Problem(string Code, string Message);
    private sealed record PairStart(string Name, byte[] Commitment);
    private sealed record PairReveal(string Id, byte[] Nonce);
    private sealed record PairCollect(string Id);
    private sealed record PairToken(string Token);
    private sealed record LaunchRequest(string Id, string? Game = null);
    private sealed record GameRequest(string Id);
    private sealed record StreamPair(string? Pin);
    private sealed record SyncRequest(string? Revision);
    private sealed record ProbeRequest(int Mbps);
    private sealed record ProbeTicket(byte[] Ticket);
    private sealed record TuningRequest(int? LossProtection, int? MaxMbps, string? Encoder)
    {
        public bool TryRead(out StreamTuning tuning)
        {
            EncoderEffort? encoder = Encoder switch { "fast" => EncoderEffort.Fast, "balanced" => EncoderEffort.Balanced, "accurate" => EncoderEffort.Accurate, _ => null };
            tuning = new StreamTuning(LossProtection, MaxMbps, encoder);
            return tuning.IsValid && (Encoder is null || encoder is not null);
        }
    }
}
