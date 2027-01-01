using System.Security.Cryptography;
using System.Text.Json;
using SuperExp.Core.Apollo;

namespace SuperExp.App;

/// <summary>Accesso alla pagina web di Apollo su questo PC. La password resta cifrata da Windows per questo utente.</summary>
internal static class ApolloDoor
{
    private static readonly string FilePath = Path.Combine(AppFolders.Data, "apollo.bin");

    public static ApolloWeb Open() => new(new HttpClient(new HttpClientHandler
    {
        UseCookies = false,
        AllowAutoRedirect = false,
        UseProxy = false,
        // Apollo si firma il certificato da sé. Si accetta perché l'indirizzo è questo stesso PC e non si esce in rete.
        ServerCertificateCustomValidationCallback = (request, _, _, _) => request.RequestUri!.IsLoopback,
    }) { BaseAddress = Apollo.WebPage, Timeout = TimeSpan.FromSeconds(8) }, Read, Save);

    public static ApolloLogin? Read()
    {
        try
        {
            return File.Exists(FilePath)
                ? JsonSerializer.Deserialize<ApolloLogin>(ProtectedData.Unprotect(File.ReadAllBytes(FilePath), null, DataProtectionScope.CurrentUser)) : null;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or CryptographicException or JsonException) { return null; }
    }

    private static void Save(ApolloLogin login) =>
        File.WriteAllBytes(FilePath, ProtectedData.Protect(JsonSerializer.SerializeToUtf8Bytes(login), null, DataProtectionScope.CurrentUser));
}
