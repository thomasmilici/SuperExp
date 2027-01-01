using System.Security.Cryptography;
using System.Text.Json;

namespace SuperExp.Core.Updates;

/// <summary>Versioni pubblicate su GitHub. Le prove, che hanno un trattino nel numero, si propongono solo a chi ne usa già una.</summary>
public sealed class Updates(HttpClient web, string current)
{
    private const string Repository = "thomasmilici/SuperExp";

    /// <summary>La versione più nuova di questa che contiene il pacchetto, se c'è. Senza rete vale "nessuna".</summary>
    public async Task<string?> CheckAsync(string package, CancellationToken cancel = default)
    {
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, $"https://api.github.com/repos/{Repository}/releases?per_page=30");
            request.Headers.UserAgent.ParseAdd("SuperExp"); // GitHub rifiuta le richieste anonime senza nome del programma
            using var reply = await web.SendAsync(request, cancel);
            if (!reply.IsSuccessStatusCode || AppVersion.Parse(current) is not { } mine) return null;
            using var document = JsonDocument.Parse(await reply.Content.ReadAsStringAsync(cancel));
            return ((JsonElement?)document.RootElement).Items()
                .Where(r => r.Get("assets").Items().Any(a => a.Get("name").Text() == package))
                .Select(r => r.Get("tag_name").Text() is ['v', .. var version] ? AppVersion.Parse(version) : null)
                .Where(v => v is not null && v.CompareTo(mine) > 0 && (!v.IsTrial || mine.IsTrial))
                .Max()?.Text;
        }
        catch (Exception e) when (e is HttpRequestException or JsonException or InvalidOperationException) { return null; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return null; }
    }

    /// <summary>Scarica un pacchetto e lo tiene solo se corrisponde all'impronta pubblicata.</summary>
    public async Task<string?> DownloadAsync(string version, string package, string folder, CancellationToken cancel = default)
    {
        var root = $"https://github.com/{Repository}/releases/download/v{version}/";
        var file = Path.Combine(folder, package);
        try
        {
            var expected = (await web.GetStringAsync(root + "SHA256SUMS", cancel)).Split('\n')
                .Select(l => l.Split(' ', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
                .FirstOrDefault(p => p.Length == 2 && p[1].TrimStart('*') == package)?[0];
            await using (var from = await web.GetStreamAsync(root + package, cancel))
            await using (var to = File.Create(file))
                await from.CopyToAsync(to, cancel);
            await using (var downloaded = File.OpenRead(file))
                if (string.Equals(expected, Convert.ToHexString(await SHA256.HashDataAsync(downloaded, cancel)), StringComparison.OrdinalIgnoreCase))
                    return file;
        }
        catch (Exception e) when (e is HttpRequestException or IOException) { }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { }
        File.Delete(file);
        return null;
    }
}
