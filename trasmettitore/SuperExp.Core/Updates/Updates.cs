using System.Text.Json;

namespace SuperExp.Core.Updates;

/// <summary>Versioni pubblicate su GitHub. Le prove, che hanno un trattino nel numero, si propongono solo a chi ne usa già una.</summary>
public sealed class Updates(HttpClient web, string current)
{
    private const string Repository = "thomasmilici/SuperExp";

    /// <summary>La versione più nuova di questa che contiene il pacchetto, se c'è. Senza rete vale "nessuna".</summary>
    public async Task<string?> CheckAsync(string package, CancellationToken cancel = default) =>
        AppVersion.Parse(current) is { } mine && await NewestAsync(package, cancel) is { } found && found.CompareTo(mine) > 0 ? found.Text : null;

    /// <summary>Da dove un dispositivo nuovo scarica la versione più recente del pacchetto, anche se questa copia è già aggiornata.</summary>
    public async Task<Uri?> LatestAsync(string package, CancellationToken cancel = default) =>
        await NewestAsync(package, cancel) is { } found ? new Uri(Folder(found.Text) + package) : null;

    private static string Folder(string version) => $"https://github.com/{Repository}/releases/download/v{version}/";

    private async Task<AppVersion?> NewestAsync(string package, CancellationToken cancel)
    {
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, $"https://api.github.com/repos/{Repository}/releases?per_page=30");
            request.Headers.UserAgent.ParseAdd("SuperExp"); // GitHub rifiuta le richieste anonime senza nome del programma
            using var reply = await web.SendAsync(request, cancel);
            if (!reply.IsSuccessStatusCode) return null;
            var trials = AppVersion.Parse(current) is { IsTrial: true };
            using var document = JsonDocument.Parse(await reply.Content.ReadAsStringAsync(cancel));
            return ((JsonElement?)document.RootElement).Items()
                .Where(r => r.Get("assets").Items().Any(a => a.Get("name").Text() == package))
                .Select(r => r.Get("tag_name").Text() is ['v', .. var version] ? AppVersion.Parse(version) : null)
                .Where(v => v is not null && (!v.IsTrial || trials))
                .Max();
        }
        catch (Exception e) when (e is HttpRequestException or JsonException or InvalidOperationException) { return null; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return null; }
    }

    /// <summary>Scarica un pacchetto e lo tiene solo se corrisponde all'impronta pubblicata.</summary>
    public async Task<string?> DownloadAsync(string version, string package, string folder, CancellationToken cancel = default)
    {
        var root = Folder(version);
        string? expected;
        try
        {
            expected = (await web.GetStringAsync(root + "SHA256SUMS", cancel)).Split('\n')
                .Select(l => l.Split(' ', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
                .FirstOrDefault(p => p.Length == 2 && p[1].TrimStart('*') == package)?[0];
        }
        catch (HttpRequestException) { return null; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return null; }
        await using var file = await VerifiedDownload.OpenAsync(web, new Uri(root + package), expected, Path.Combine(folder, package), cancel);
        return file?.Name;
    }
}
