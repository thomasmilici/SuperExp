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

    public static bool HasSuperExp
    {
        get
        {
            try { return AppsFile is { } file && File.Exists(file) && ApolloApps.HasSuperExp(File.ReadAllText(file), Program.BridgeCommand); }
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

    /// <summary>Da eseguire come amministratore.</summary>
    public static void AddSuperExp()
    {
        var file = AppsFile ?? throw new InvalidOperationException("Apollo non è installato.");
        var changed = ApolloApps.AddSuperExp(File.ReadAllText(file), Program.BridgeCommand);
        if (changed is not null)
        {
            var backup = file + ".prima-di-superexp";
            if (!File.Exists(backup)) File.Copy(file, backup);
            // Si riscrive lo stesso file, così restano i suoi permessi.
            File.WriteAllText(file, changed);
        }

        using var service = new ServiceController(ServiceName);
        var wait = TimeSpan.FromSeconds(30);
        if (changed is not null && service.Status == ServiceControllerStatus.Running)
        {
            service.Stop();
            service.WaitForStatus(ServiceControllerStatus.Stopped, wait);
        }
        if (service.Status != ServiceControllerStatus.Running)
        {
            service.Start();
            service.WaitForStatus(ServiceControllerStatus.Running, wait);
        }
    }
}
