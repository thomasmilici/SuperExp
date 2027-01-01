using System.ComponentModel;
using System.Diagnostics;
using Microsoft.Win32;
using SuperExp.Servizio;

namespace SuperExp.App;

/// <summary>Com'è andata la preparazione. I numeri passano tra i due processi: non si riusano.</summary>
internal enum SetupOutcome { Ready = 0, Failed = 1, DownloadFailed = 3, InstallFailed = 4, Denied = 5, Busy = 6 }

/// <summary>Le uniche operazioni che chiedono il permesso di amministratore, tutte insieme e una volta sola.</summary>
internal static class Setup
{
    public const int ServicePort = 47811;
    private const string RuleName = "SuperExp";

    /// <summary>Chiede il permesso e prepara il PC.</summary>
    public static Task<SetupOutcome> RequestAsync() => RequestAsync("prepara");

    /// <summary>Chiede il permesso e dà ad Apollo una password nuova. All'altro processo arriva solo l'impronta.</summary>
    public static Task<SetupOutcome> RequestPasswordAsync(string salt, string seal) => RequestAsync("password-apollo", salt, seal);

    private static async Task<SetupOutcome> RequestAsync(params string[] arguments)
    {
        try
        {
            using var process = Process.Start(new ProcessStartInfo(Environment.ProcessPath!, arguments) { UseShellExecute = true, Verb = "runas" })!;
            await process.WaitForExitAsync();
            return Enum.IsDefined((SetupOutcome)process.ExitCode) ? (SetupOutcome)process.ExitCode : SetupOutcome.Failed;
        }
        catch (Win32Exception) { return SetupOutcome.Denied; } // permesso negato
    }

    /// <summary>Lato amministratore.</summary>
    public static async Task<SetupOutcome> RunAsync()
    {
        var program = Environment.ProcessPath!;
        // Una vecchia regola di blocco, creata da un "Annulla" nell'avviso di Windows, vincerebbe sulle nostre.
        Firewall("delete", "rule", "name=all", $"program={program}");
        Firewall("delete", "rule", $"name={RuleName}");
        // La rete di casa è spesso segnata come pubblica: il limite è la rete locale, non il profilo.
        var ok = Firewall("add", "rule", $"name={RuleName}", "dir=in", "action=allow", $"program={program}", "protocol=TCP", $"localport={ServicePort}", "remoteip=localsubnet", "profile=any")
            & Firewall("add", "rule", $"name={RuleName}", "dir=in", "action=allow", $"program={program}", "protocol=UDP", $"localport={Discovery.DefaultPort}", "remoteip=localsubnet", "profile=any");
        Log.Write(ok ? "Regole del firewall aggiunte." : "Regole del firewall non riuscite.");
        if (Apollo.Folder is null)
        {
            if (await ApolloSetup.InstallAsync() is var installed and not SetupOutcome.Ready) return installed;
            await Apollo.WaitUntilReadyAsync(TimeSpan.FromMinutes(1));
        }
        Apollo.AddSuperExp();
        Log.Write("Voce e schermo di Apollo pronti.");
        // Senza aiutante si gioca lo stesso: mancano solo le regolazioni che valgono sul PC.
        try { ApolloTuner.Install(); Log.Write("Regolazioni di Apollo attive."); }
        catch (Exception e) { Log.Write($"Regolazioni di Apollo non attive: {e.Message}"); }
        Registry.SetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\SuperExp", "Preparato", program);
        return ok ? SetupOutcome.Ready : SetupOutcome.Failed;
    }

    /// <summary>Lato amministratore.</summary>
    public static SetupOutcome SetPassword(string salt, string seal)
    {
        Apollo.SetPassword(salt, seal);
        Log.Write("Apollo ha una password nuova.");
        return SetupOutcome.Ready;
    }

    public static bool IsDone => WasDone && Apollo.HasSuperExp;

    /// <summary>Preparato da una versione precedente, che ad Apollo chiedeva altro: si gioca lo stesso, ma va aggiornato.</summary>
    public static bool IsOutdated => WasDone && Apollo.Folder is not null && !Apollo.HasSuperExp;

    private static bool WasDone =>
        Registry.GetValue(@"HKEY_LOCAL_MACHINE\SOFTWARE\SuperExp", "Preparato", null) is string program
        && string.Equals(program, Environment.ProcessPath, StringComparison.OrdinalIgnoreCase);

    private static bool Firewall(params string[] arguments)
    {
        var start = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "netsh.exe")) { CreateNoWindow = true, UseShellExecute = false };
        foreach (var a in (string[])["advfirewall", "firewall", .. arguments]) start.ArgumentList.Add(a);
        using var process = Process.Start(start)!;
        process.WaitForExit();
        return process.ExitCode == 0;
    }
}

/// <summary>Avvio insieme a Windows, solo per questo utente.</summary>
internal static class Autostart
{
    private const string Key = @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Run";
    private static string Command => $"\"{Environment.ProcessPath}\" --nascosto";

    public static bool Enabled
    {
        get => string.Equals(Registry.GetValue(Key, "SuperExp", null) as string, Command, StringComparison.OrdinalIgnoreCase);
        set
        {
            if (value) { Registry.SetValue(Key, "SuperExp", Command); return; }
            using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Run", writable: true);
            key?.DeleteValue("SuperExp", throwOnMissingValue: false);
        }
    }
}
