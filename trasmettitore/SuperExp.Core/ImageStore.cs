using System.Security.Cryptography;
using System.Text;

namespace SuperExp.Core;

/// <summary>Immagini scaricate dai negozi. Il nome del file viene dall'indirizzo, che quindi non decide mai dove si scrive.</summary>
public sealed class ImageStore
{
    private const int LargestImage = 20 * 1024 * 1024;
    private static readonly HashSet<string> Hosts = ["store-images.s-microsoft.com", "shared.steamstatic.com"];

    private readonly string _folder;
    private readonly HttpClient _web;

    public ImageStore(string folder, HttpClient web)
    {
        (_folder, _web) = (folder, web);
        Directory.CreateDirectory(folder);
    }

    public string? Find(string? url) => url is not null && FileOf(url) is var file && File.Exists(file) ? file : null;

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
