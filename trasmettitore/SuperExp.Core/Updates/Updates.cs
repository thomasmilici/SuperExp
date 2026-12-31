using System.Security.Cryptography;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace SuperExp.Core.Updates;

/// <summary>Versioni pubblicate su GitHub. Le prove, che hanno un trattino nel numero, non si propongono mai.</summary>
public sealed partial class Updates(HttpClient web, string current)
{
    private const string Repository = "thomasmilici/SuperExp";

    /// <summary>La versione più nuova di questa, se c'è. Senza rete vale "nessuna".</summary>
    public async Task<string?> CheckAsync(CancellationToken cancel = default)
    {
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Get, $"https://api.github.com/repos/{Repository}/releases/latest");
            request.Headers.UserAgent.ParseAdd("SuperExp"); // GitHub rifiuta le richieste anonime senza nome del programma
            using var reply = await web.SendAsync(request, cancel);
            if (!reply.IsSuccessStatusCode) return null;
            using var document = JsonDocument.Parse(await reply.Content.ReadAsStringAsync(cancel));
            return document.RootElement.TryGetProperty("tag_name", out var tag) && tag.GetString() is ['v', .. var version] && IsNewer(version) ? version : null;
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

    private bool IsNewer(string candidate)
    {
        var (a, b) = (Version().Match(candidate), Version().Match(current));
        if (!a.Success || !b.Success) return false;
        var difference = Numbers(a).CompareTo(Numbers(b));
        return difference > 0 || difference == 0 && !a.Groups[4].Success && b.Groups[4].Success;
    }

    private static (int, int, int) Numbers(Match m) => (int.Parse(m.Groups[1].Value), int.Parse(m.Groups[2].Value), int.Parse(m.Groups[3].Value));

    [GeneratedRegex(@"\A(\d{1,6})\.(\d{1,6})\.(\d{1,6})(-.+)?\z")]
    private static partial Regex Version();
}
