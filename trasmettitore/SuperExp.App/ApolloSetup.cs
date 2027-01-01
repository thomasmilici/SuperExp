using System.Diagnostics;
using SuperExp.Core.Updates;

namespace SuperExp.App;

/// <summary>
/// Installa Apollo dalla sua pagina ufficiale, se manca. La versione è quella provata con SuperExp e non cambia da sola:
/// per passare a una nuova si cambiano qui numero e impronta, dopo averla provata.
/// </summary>
internal static class ApolloSetup
{
    private const string Version = "0.4.6";
    private const string Sha256 = "42B2AEFAACB3474511517A56B96EE9F0517F30AC38B5DD2FDA9FD5B478F5021A";
    private static readonly Uri Address = new($"https://github.com/ClassicOldSong/Apollo/releases/download/v{Version}/Apollo-{Version}.exe");

    /// <summary>Da eseguire come amministratore. Installa anche lo schermo e il controller virtuali, che fanno parte di Apollo.</summary>
    public static async Task<SetupOutcome> InstallAsync()
    {
        var folder = Directory.CreateTempSubdirectory("superexp-").FullName;
        try
        {
            Log.Write($"Scarico Apollo {Version}.");
            using var web = new HttpClient { Timeout = TimeSpan.FromMinutes(10) };
            await using var installer = await VerifiedDownload.OpenAsync(web, Address, Sha256, Path.Combine(folder, "apollo.exe"));
            if (installer is null)
            {
                Log.Write("Apollo non scaricato, oppure l'impronta non è quella attesa.");
                return SetupOutcome.DownloadFailed;
            }
            using var process = Process.Start(new ProcessStartInfo(installer.Name, "/S") { UseShellExecute = false })!;
            using var limit = new CancellationTokenSource(TimeSpan.FromMinutes(10));
            await process.WaitForExitAsync(limit.Token);
            Log.Write($"Installazione di Apollo finita, codice {process.ExitCode}.");
            return Apollo.Folder is not null ? SetupOutcome.Ready : SetupOutcome.InstallFailed;
        }
        catch (OperationCanceledException)
        {
            Log.Write("L'installazione di Apollo non è finita in 10 minuti.");
            return SetupOutcome.InstallFailed;
        }
        finally
        {
            try { Directory.Delete(folder, recursive: true); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { }
        }
    }
}
