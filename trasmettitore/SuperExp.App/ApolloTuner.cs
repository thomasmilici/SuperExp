using System.Diagnostics;
using System.Net.NetworkInformation;
using System.Security.AccessControl;
using System.Security.Principal;
using Microsoft.Win32;
using SuperExp.Core.Apollo;
using SuperExp.Servizio;

namespace SuperExp.App;

/// <summary>
/// Cambia le impostazioni di Apollo. Il suo file è degli amministratori, quindi "Prepara questo PC" installa un aiutante:
/// uno script che l'utente non può modificare e un'attività pianificata che l'utente può solo avviare.
/// SuperExp scrive le scelte nel registro, avvia l'attività e guarda il risultato nel file di Apollo.
/// </summary>
internal sealed class ApolloTuner(Func<bool> playing) : IStreamTuner
{
    private const string TaskName = @"SuperExp\Regola Apollo";
    private const string RequestKey = @"SOFTWARE\SuperExp\Apollo";
    private static readonly string Script = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "SuperExp", "regola-apollo.ps1");
    private static readonly TimeSpan Patience = TimeSpan.FromSeconds(35);

    private readonly SemaphoreSlim _one = new(1);

    public bool IsPrepared => IsInstalled;

    /// <summary>L'aiutante c'è ed è quello di questa versione.</summary>
    public static bool IsInstalled
    {
        get
        {
            try
            {
                using var key = Registry.LocalMachine.OpenSubKey(RequestKey);
                return key is not null && File.Exists(Script) && File.ReadAllText(Script) == Text;
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
        }
    }

    private static string Text
    {
        get
        {
            using var reader = new StreamReader(typeof(ApolloTuner).Assembly.GetManifestResourceStream("regola-apollo.ps1")!);
            return reader.ReadToEnd();
        }
    }

    public async Task<TuningResult> ApplyAsync(StreamTuning tuning)
    {
        await _one.WaitAsync();
        try
        {
            if (Changes(tuning) is not { } changes) return TuningResult.Failed;
            if (changes.Count == 0) return TuningResult.Applied;
            if (playing() || Apollo.IsStreaming) return TuningResult.Busy;
            if (!IsInstalled) return TuningResult.NotPrepared;
            Log.Write($"Regolazioni di Apollo: {string.Join(", ", changes.Select(c => $"{c.Key} {c.Value ?? "tolto"}"))}.");

            // Senza ReadWriteSubTree .NET considera la chiave di sola lettura, qualunque diritto si chieda.
            using (var key = Registry.LocalMachine.OpenSubKey(RequestKey, RegistryKeyPermissionCheck.ReadWriteSubTree, RegistryRights.SetValue | RegistryRights.QueryValues)!)
                foreach (var name in ApolloConfig.Keys)
                {
                    if (changes.TryGetValue(name, out var value)) key.SetValue(name, value ?? "");
                    else key.DeleteValue(name, throwOnMissingValue: false);
                }
            if (!Run("schtasks.exe", "/run", "/tn", TaskName)) return TuningResult.Failed;

            var watch = Stopwatch.StartNew();
            while (watch.Elapsed < Patience)
            {
                await Task.Delay(300);
                // L'aiutante scrive ad Apollo fermo: se il file è quello nuovo e Apollo risponde, sta usando quello.
                if (Changes(tuning) is { Count: 0 } && Apollo.IsRunning && Apollo.IsListening) return TuningResult.Applied;
            }
            Log.Write("Apollo non ha preso le regolazioni in tempo.");
            return TuningResult.Failed;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Security.SecurityException)
        {
            Log.Write($"Regolazioni non riuscite: {e.Message}");
            return TuningResult.Failed;
        }
        finally { _one.Release(); }
    }

    private static IReadOnlyDictionary<string, string?>? Changes(StreamTuning tuning)
    {
        if (Apollo.ConfigFile is not { } file) return null;
        try
        {
            var original = file + ".prima-di-superexp";
            return ApolloConfig.Changes(File.Exists(file) ? File.ReadAllText(file) : "", File.Exists(original) ? File.ReadAllText(original) : null, tuning);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return null; }
    }

    /// <summary>Da eseguire come amministratore.</summary>
    public static void Install()
    {
        var file = Apollo.ConfigFile ?? throw new InvalidOperationException("Apollo non è installato.");
        Directory.CreateDirectory(Path.GetDirectoryName(Script)!);
        File.WriteAllText(Script, Text);

        using (var key = Registry.LocalMachine.CreateSubKey(RequestKey))
        {
            // Chi è seduto al PC può scrivere le scelte; l'aiutante controlla comunque ogni valore.
            var access = key.GetAccessControl();
            access.AddAccessRule(new RegistryAccessRule(new SecurityIdentifier(WellKnownSidType.InteractiveSid, null),
                RegistryRights.SetValue | RegistryRights.QueryValues, AccessControlType.Allow));
            key.SetAccessControl(access);
        }

        var definition = Path.Combine(Path.GetDirectoryName(Script)!, "regola-apollo.xml");
        File.WriteAllText(definition, HelperTask.Definition(Script, file, Apollo.ServiceName), System.Text.Encoding.Unicode);
        var ok = Run("schtasks.exe", "/create", "/f", "/tn", TaskName, "/xml", definition);
        File.Delete(definition);
        if (!ok) throw new InvalidOperationException("Windows non ha accettato l'attività pianificata.");
    }

    private static bool Run(string program, params string[] arguments)
    {
        using var process = Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, program), arguments) { CreateNoWindow = true, UseShellExecute = false })!;
        process.WaitForExit();
        return process.ExitCode == 0;
    }
}
