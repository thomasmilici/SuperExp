using System.Security.Cryptography;

namespace SuperExp.Core.Updates;

/// <summary>Scarica un programma e lo consegna solo se l'impronta è quella attesa.</summary>
public static class VerifiedDownload
{
    /// <returns>Il file aperto: finché resta così nessuno può sostituirlo prima che venga avviato. Null se non va usato.</returns>
    public static async Task<FileStream?> OpenAsync(HttpClient web, Uri address, string? sha256, string file, CancellationToken cancel = default)
    {
        FileStream? saved = null;
        try
        {
            await using (var from = await web.GetStreamAsync(address, cancel))
            await using (var to = File.Create(file))
                await from.CopyToAsync(to, cancel);
            saved = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.Read);
            if (string.Equals(sha256, Convert.ToHexString(await SHA256.HashDataAsync(saved, cancel)), StringComparison.OrdinalIgnoreCase)) return saved;
        }
        catch (Exception e) when (e is HttpRequestException or IOException) { }
        catch (OperationCanceledException) when (!cancel.IsCancellationRequested) { }
        saved?.Dispose();
        File.Delete(file);
        return null;
    }
}
