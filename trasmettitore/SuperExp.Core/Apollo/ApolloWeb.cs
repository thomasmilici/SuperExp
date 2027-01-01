using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace SuperExp.Core.Apollo;

/// <summary>Nome e password della pagina web di Apollo.</summary>
public sealed record ApolloLogin(string Name, string Password);

public enum ApolloAccess { Unavailable, NeedsPassword, Ready }

public enum PinOutcome { Unavailable, NeedsPassword, NotAskedYet, Accepted }

/// <summary>
/// La pagina web di Apollo, usata al posto dell'utente. Se Apollo è nuovo la password la crea SuperExp;
/// se ce n'è già una va scritta una volta, e non si cambia mai.
/// </summary>
/// <param name="web">Con l'indirizzo di Apollo su questo PC, senza biscotti e senza reindirizzamenti automatici.</param>
/// <param name="read">Legge nome e password conservati.</param>
/// <param name="save">Li conserva, solo dopo che Apollo li ha accettati.</param>
public sealed class ApolloWeb(HttpClient web, Func<ApolloLogin?> read, Action<ApolloLogin> save)
{
    public const string OwnName = "superexp";

    /// <summary>Quanto si aspetta che il dispositivo compaia tra quelli abbinati.</summary>
    public TimeSpan Patience { get; set; } = TimeSpan.FromSeconds(6);

    private string? _session;

    /// <summary>Entra con la password conservata, oppure ne crea una se Apollo non ne ha.</summary>
    public async Task<ApolloAccess> OpenAsync(CancellationToken cancel = default)
    {
        if (read() is { } known && await LoginAsync(known, cancel) is var entered and not ApolloAccess.NeedsPassword) return entered;
        var login = new ApolloLogin(OwnName, RandomNumberGenerator.GetHexString(24, lowercase: true));
        // Apollo accetta una password senza chiedere la precedente solo se non ne ha ancora una.
        using var reply = await PostAsync("/api/password", new { newUsername = login.Name, newPassword = login.Password, confirmNewPassword = login.Password }, cancel);
        if (reply is null) return ApolloAccess.Unavailable;
        if (!reply.IsSuccessStatusCode) return ApolloAccess.NeedsPassword;
        save(login);
        return await LoginAsync(login, cancel);
    }

    /// <summary>Prova nome e password scritti dall'utente e li conserva se sono giusti.</summary>
    public async Task<ApolloAccess> UseAsync(ApolloLogin login, CancellationToken cancel = default)
    {
        var access = await LoginAsync(login, cancel);
        if (access == ApolloAccess.Ready) save(login);
        return access;
    }

    /// <summary>
    /// Consegna ad Apollo il codice che Moonlight sta usando su un dispositivo e gli dà i permessi per giocare.
    /// Apollo li dà da sé solo al primo dispositivo: agli altri lascerebbe guardare, ma non avviare né usare il controller.
    /// </summary>
    public async Task<PinOutcome> SendPinAsync(string pin, string device, CancellationToken cancel = default)
    {
        if (await ClientsAsync(cancel) is not { } before)
        {
            // Apollo tiene una sessione sola: se qualcuno apre la sua pagina la nostra finisce, e si rientra.
            if (await OpenAsync(cancel) is var access and not ApolloAccess.Ready)
                return access == ApolloAccess.Unavailable ? PinOutcome.Unavailable : PinOutcome.NeedsPassword;
            if (await ClientsAsync(cancel) is not { } again) return PinOutcome.Unavailable;
            before = again;
        }
        using (var reply = await PostAsync("/api/pin", new { pin, name = device }, cancel))
        {
            if (reply is not { IsSuccessStatusCode: true }) return PinOutcome.Unavailable;
            if ((await ReadAsync(reply, cancel))?["status"]?.GetValueKind() != JsonValueKind.True) return PinOutcome.NotAskedYet;
        }

        var known = before.Select(Id).ToHashSet();
        for (var until = DateTime.UtcNow + Patience; ;)
        {
            if ((await ClientsAsync(cancel))?.FirstOrDefault(c => !known.Contains(Id(c))) is { } added)
            {
                added["perm"] = PlayPermissions;
                using var reply = await PostAsync("/api/clients/update", added, cancel);
                return reply is { IsSuccessStatusCode: true } ? PinOutcome.Accepted : PinOutcome.Unavailable;
            }
            if (DateTime.UtcNow >= until) return PinOutcome.NotAskedYet; // Moonlight ha rinunciato: il ricevitore riprova
            await Task.Delay(200, cancel);
        }
    }

    // Vedere l'elenco, guardare, avviare, e comandare con controller, tocco, penna, mouse e tastiera. Niente appunti, file o comandi.
    private const uint PlayPermissions = 0x07001F00;

    private static string? Id(JsonObject client) => (string?)client["uuid"];

    /// <returns>I dispositivi abbinati ad Apollo, oppure null se bisogna rientrare.</returns>
    private async Task<List<JsonObject>?> ClientsAsync(CancellationToken cancel)
    {
        if (_session is null) return null;
        using var reply = await SendAsync(new HttpRequestMessage(HttpMethod.Get, "/api/clients/list"), cancel);
        return reply is { IsSuccessStatusCode: true } ? (await ReadAsync(reply, cancel))?["named_certs"]?.AsArray().OfType<JsonObject>().ToList() : null;
    }

    private async Task<ApolloAccess> LoginAsync(ApolloLogin login, CancellationToken cancel)
    {
        _session = null;
        using var reply = await PostAsync("/api/login", new { username = login.Name, password = login.Password }, cancel);
        if (reply is null) return ApolloAccess.Unavailable;
        if (reply.IsSuccessStatusCode && reply.Headers.TryGetValues("Set-Cookie", out var cookies))
            _session = cookies.First().Split(';')[0];
        return _session is null ? ApolloAccess.NeedsPassword : ApolloAccess.Ready;
    }

    private static async Task<JsonObject?> ReadAsync(HttpResponseMessage reply, CancellationToken cancel)
    {
        try { return JsonNode.Parse(await reply.Content.ReadAsStringAsync(cancel)) as JsonObject; }
        catch (JsonException) { return null; }
    }

    private Task<HttpResponseMessage?> PostAsync(string path, object body, CancellationToken cancel) =>
        SendAsync(new HttpRequestMessage(HttpMethod.Post, path) { Content = new StringContent(JsonSerializer.Serialize(body), Encoding.UTF8, "application/json") }, cancel);

    /// <returns>Null se Apollo non risponde.</returns>
    private async Task<HttpResponseMessage?> SendAsync(HttpRequestMessage request, CancellationToken cancel)
    {
        using (request)
        {
            if (_session is not null) request.Headers.Add("Cookie", _session);
            try { return await web.SendAsync(request, cancel); }
            catch (HttpRequestException) { return null; }
            catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return null; }
        }
    }
}
