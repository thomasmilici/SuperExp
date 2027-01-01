using System.Security.Cryptography;
using System.Text;

namespace SuperExp.Core;

/// <summary>Immagini scaricate dai negozi. Il nome del file viene dall'indirizzo, che quindi non decide mai dove si scrive.</summary>
public sealed class ImageStore
{
    private const int LargestImage = 20 * 1024 * 1024;
    private static readonly HashSet<string> Hosts = ["store-images.s-microsoft.com", "shared.steamstatic.com", "cdn1.epicgames.com", "cdn2.unrealengine.com"];

    private readonly string _folder;
    private readonly HttpClient _web;

    public ImageStore(string folder, HttpClient web)
    {
        (_folder, _web) = (folder, web);
        Directory.CreateDirectory(folder);
    }

    public string? Find(string? url) => url is not null && FileOf(url) is var file && File.Exists(file) ? file : null;

    /// <summary>La prima immagine, a meno che manchi o sia quasi vuota (un logo su fondo nero) e ci sia la riserva.</summary>
    public string? Best(string? url, string? spare)
    {
        var first = Find(url);
        return first is null || IsAlmostEmpty(first) ? Find(spare) ?? first : first;
    }

    // Un JPEG quasi tutto di un colore pesa pochissimo per la sua misura: circa 0,06 byte per punto contro gli 0,2 di una locandina normale.
    private static bool IsAlmostEmpty(string file)
    {
        try
        {
            var content = File.ReadAllBytes(file);
            return JpegPixels(content) is > 0 and var pixels && content.Length < pixels * 0.1;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
    }

    private static long JpegPixels(byte[] c)
    {
        for (var i = 2; i + 8 < c.Length && c[i] == 0xFF; i += 2 + (c[i + 2] << 8 | c[i + 3]))
            if (c[i + 1] is >= 0xC0 and <= 0xCF and not (0xC4 or 0xC8 or 0xCC))
                return (long)(c[i + 5] << 8 | c[i + 6]) * (c[i + 7] << 8 | c[i + 8]);
        return 0;
    }

    /// <returns>Vero se è arrivata un'immagine nuova.</returns>
    public async Task<bool> DownloadAsync(string? url, CancellationToken cancel = default)
    {
        if (!Uri.TryCreate(url, UriKind.Absolute, out var address) || address.Scheme != Uri.UriSchemeHttps || !Hosts.Contains(address.Host)) return false;
        var file = FileOf(url);
        if (File.Exists(file)) return false;
        try
        {
            using var reply = await _web.GetAsync(address, HttpCompletionOption.ResponseHeadersRead, cancel);
            if (!reply.IsSuccessStatusCode || reply.Content.Headers.ContentLength > LargestImage) return false;
            var content = await reply.Content.ReadAsByteArrayAsync(cancel);
            if (content.Length > LargestImage || !IsImage(content)) return false;
            await File.WriteAllBytesAsync(file + ".nuovo", content, cancel);
            File.Move(file + ".nuovo", file, true);
            return true;
        }
        catch (Exception e) when (e is HttpRequestException or IOException) { return false; }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { return false; }
    }

    public void KeepOnly(IEnumerable<string?> urls)
    {
        var keep = urls.OfType<string>().Select(FileOf).ToHashSet(StringComparer.OrdinalIgnoreCase);
        foreach (var file in Directory.GetFiles(_folder).Where(f => !keep.Contains(f)))
            try { File.Delete(file); }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } // in uso: alla prossima
    }

    private string FileOf(string url) => Path.Combine(_folder, Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(url)))[..32] + ".jpg");

    private static bool IsImage(byte[] c) => c is [0xFF, 0xD8, 0xFF, ..] or [0x89, 0x50, 0x4E, 0x47, ..];
}
