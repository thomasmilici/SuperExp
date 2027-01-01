using System.ComponentModel;
using System.Net.NetworkInformation;
using System.ServiceProcess;
using Microsoft.Win32;
using SuperExp.Core.Apollo;

namespace SuperExp.App;

/// <summary>Tutto quello che SuperExp sa di Apollo. Con un altro programma di streaming cambia solo questo file.</summary>
internal static class Apollo
{
    public const string ServiceName = "ApolloService";
    private const int DefaultPort = 47989;

    /// <summary>Cartella di Apollo, letta dal suo servizio.</summary>
    public static string? Folder
    {
        get
        {
            // ImagePath: "<cartella>\tools\sunshinesvc.exe", con o senza virgolette.
            var path = (Registry.GetValue($@"HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Services\{ServiceName}", "ImagePath", null) as string)?.Trim();
            if (path is null) return null;
            if (path.StartsWith('"')) path = path[1..].Split('"')[0];
            return Path.GetDirectoryName(Path.GetDirectoryName(path)) is { } folder && Directory.Exists(folder) ? folder : null;
        }
    }

    public static string? AppsFile => Folder is { } folder ? Path.Combine(folder, "config", "apps.json") : null;
    public static string? ConfigFile => Folder is { } folder ? Path.Combine(folder, "config", "sunshine.conf") : null;

    public static bool IsRunning
    {
        get
        {
            try
            {
                using var service = new ServiceController(ServiceName);
                return service.Status == ServiceControllerStatus.Running;
            }
            catch (Exception e) when (e is InvalidOperationException or Win32Exception) { return false; }
        }
    }

    /// <summary>La voce SuperExp c'è, e durante il gioco resta acceso solo lo schermo trasmesso.</summary>
    public static bool HasSuperExp
    {
        get
        {
            try
            {
                return AppsFile is { } file && File.Exists(file) && ApolloApps.HasSuperExp(File.ReadAllText(file), Program.BridgeCommand)
                    && ApolloConfig.OnlyStreamedScreen(ReadSettings()) is null;
            }
            catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return false; }
        }
    }

    /// <summary>
    /// Apollo apre le porte di video, controllo e audio solo mentre qualcuno guarda: basta vedere se ci sono.
    /// </summary>
    public static bool IsStreaming
    {
        get
        {
            var ports = IPGlobalProperties.GetIPGlobalProperties().GetActiveUdpListeners().Select(l => l.Port).ToHashSet();
            var first = Port.Value;
            return ports.Contains(first + 9) || ports.Contains(first + 10) || ports.Contains(first + 11);
        }
    }

    /// <summary>Apollo ha finito di avviarsi e accetta i dispositivi.</summary>
    public static bool IsListening => IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners().Any(l => l.Port == Port.Value);

    private static readonly Lazy<int> Port = new(() =>
    {
        try
        {
            return File.ReadLines(ConfigFile!)
                .Select(l => l.Split('=', 2, StringSplitOptions.TrimEntries))
                .Where(p => p is ["port", _]).Select(p => int.TryParse(p[1], out var port) ? port : DefaultPort)
                .FirstOrDefault(DefaultPort);
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or ArgumentNullException) { return DefaultPort; }
    });

    /// <summary>La pagina web di Apollo, vista da questo PC.</summary>
    public static Uri WebPage => new($"https://127.0.0.1:{Port.Value + 1}");

    /// <summary>
    /// Appena installato, Apollo crea il suo elenco al primo avvio: si aspetta che sia completo. Da eseguire come amministratore.
    /// </summary>
    public static async Task WaitUntilReadyAsync(TimeSpan limit)
    {
        var until = DateTime.UtcNow + limit;
        while (true)
        {
            try
            {
                if (AppsFile is { } file && File.Exists(file))
                {
                    ApolloApps.AddSuperExp(File.ReadAllText(file), Program.BridgeCommand);
                    return;
                }
            }
            catch (Exception e) when (e is IOException or FormatException && DateTime.UtcNow < until) { } // lo sta ancora scrivendo
            if (DateTime.UtcNow >= until) throw new System.TimeoutException("Apollo è installato ma non ha creato il suo elenco.");
            await Task.Delay(500);
        }
    }

    /// <summary>Da eseguire come amministratore.</summary>
    public static void AddSuperExp()
    {
        var apps = AppsFile ?? throw new InvalidOperationException("Apollo non è installato.");
        if (ApolloApps.AddSuperExp(File.ReadAllText(apps), Program.BridgeCommand) is null && ApolloConfig.OnlyStreamedScreen(ReadSettings()) is null)
        {
            Start();
            return;
        }
        Stop();
        try
        {
            Replace(apps, ApolloApps.AddSuperExp(File.ReadAllText(apps), Program.BridgeCommand));
            Replace(ConfigFile!, ApolloConfig.OnlyStreamedScreen(ReadSettings()));
        }
        finally { Start(); }
    }

    private static string ReadSettings() => ConfigFile is { } file && File.Exists(file) ? File.ReadAllText(file) : "";

    // Si riscrive lo stesso file, così restano i suoi permessi. La copia è di com'era prima di SuperExp, quindi si fa una volta sola.
    private static void Replace(string file, string? changed)
    {
        if (changed is null) return;
        var backup = file + ".prima-di-superexp";
        if (!File.Exists(backup))
        {
            if (File.Exists(file)) File.Copy(file, backup);
            else File.WriteAllText(backup, "");
        }
        File.WriteAllText(file, changed);
    }

    private static readonly TimeSpan Wait = TimeSpan.FromSeconds(30);

    /// <summary>
    /// Dà ad Apollo una password nuova. Di quella riceve solo l'impronta. Da eseguire come amministratore.
    /// </summary>
    public static void SetPassword(string salt, string seal)
    {
        var settings = ConfigFile ?? throw new InvalidOperationException("Apollo non è installato.");
        var file = ApolloPassword.FileIn(File.Exists(settings) ? File.ReadAllText(settings) : "", Path.GetDirectoryName(settings)!);
        _ = ApolloPassword.Replace(File.ReadAllText(file), salt, seal); // se non si può fare, Apollo non si ferma nemmeno
        Stop();
        try
        {
            var before = File.ReadAllText(file);
            try { File.WriteAllText(file, ApolloPassword.Replace(before, salt, seal)); }
            catch { File.WriteAllText(file, before); throw; }
        }
        finally { Start(); }
    }

    // Da fermo, Apollo non può riscrivere i suoi file mentre li si cambia.
    private static void Stop()
    {
        using var service = new ServiceController(ServiceName);
        if (service.Status != ServiceControllerStatus.Running) return;
        service.Stop();
        service.WaitForStatus(ServiceControllerStatus.Stopped, Wait);
    }

    private static void Start()
    {
        using var service = new ServiceController(ServiceName);
        if (service.Status == ServiceControllerStatus.Running) return;
        service.Start();
        service.WaitForStatus(ServiceControllerStatus.Running, Wait);
    }
}
