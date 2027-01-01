using System.Diagnostics;
using System.Security.AccessControl;
using System.Security.Cryptography;
using System.Security.Principal;
using Microsoft.Win32;
using SuperExp.Core.Apollo;

namespace SuperExp.Core.Tests;

/// <summary>
/// L'aiutante vero, su un Windows vero: crea un utente e un'attività di prova, quindi gira solo su GitHub.
/// Al posto di Apollo si riavvia la coda di stampa.
/// </summary>
public sealed class HelperOnWindowsTests
{
    private const string Task = "SuperExp-prova", User = "superexp-prova", Key = @"SOFTWARE\SuperExp\Apollo";

    [Fact]
    public async Task Un_utente_normale_cambia_solo_le_impostazioni_ammesse()
    {
        if (!OperatingSystem.IsWindows() || Environment.GetEnvironmentVariable("GITHUB_ACTIONS") != "true") return;

        var folder = Directory.CreateDirectory(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "SuperExp prova")).FullName;
        string script = Path.Combine(folder, "regola-apollo.ps1"), conf = Path.Combine(folder, "sunshine.conf"), xml = Path.Combine(folder, "attivita.xml");
        File.Copy(Path.Combine(AppContext.BaseDirectory, "regola-apollo.ps1"), script, true);
        File.WriteAllText(conf, "port = 47989\r\nnvenc_preset = 4\r\nfec_percentage = 10\r\n");
        File.WriteAllText(xml, HelperTask.Definition(script, conf, "Spooler"), System.Text.Encoding.Unicode);
        Assert.Equal(0, Run("schtasks.exe", $"/create /f /tn {Task} /xml \"{xml}\""));
        using (var key = Registry.LocalMachine.CreateSubKey(Key))
        {
            var access = key.GetAccessControl();
            access.AddAccessRule(new RegistryAccessRule(new SecurityIdentifier(WellKnownSidType.InteractiveSid, null), RegistryRights.SetValue | RegistryRights.QueryValues, AccessControlType.Allow));
            key.SetAccessControl(access);
        }

        // Oltre i 14 caratteri "net user" chiede conferma e resta fermo.
        var password = "Aa1!" + Convert.ToHexString(RandomNumberGenerator.GetBytes(5));
        Assert.Equal(0, Run("net.exe", $"user {User} {password} /add"));
        int AsUser(string program, string arguments) => Run(program, arguments, password);

        // Apre la chiave come fa SuperExp: reg.exe chiederebbe anche di creare sottochiavi, che non serve concedere.
        var write = $"$k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('{Key}', 'ReadWriteSubTree', [System.Security.AccessControl.RegistryRights]'SetValue, QueryValues'); "
            + "$k.SetValue('fec_percentage', '35'); $k.SetValue('nvenc_preset', ''); $k.SetValue('amd_quality', 'speed; calc'); $k.SetValue('global_prep_cmd', 'calc')";
        Assert.Equal(0, AsUser("powershell.exe", $"-NoProfile -NonInteractive -Command \"$ErrorActionPreference = 'Stop'; {write}\""));
        Assert.NotEqual(0, AsUser("schtasks.exe", $"/change /tn {Task} /disable"));
        Assert.NotEqual(0, AsUser("schtasks.exe", $"/delete /f /tn {Task}"));
        Assert.Equal(0, AsUser("schtasks.exe", $"/run /tn {Task}"));

        var watch = Stopwatch.StartNew();
        while (File.ReadAllText(conf).Contains("nvenc_preset") && watch.Elapsed < TimeSpan.FromSeconds(60)) await System.Threading.Tasks.Task.Delay(500);
        Assert.Equal("fec_percentage = 35\nport = 47989\n", File.ReadAllText(conf));
        Assert.Contains("nvenc_preset = 4", File.ReadAllText(conf + ".prima-di-superexp"));
        while (Run("powershell.exe", "-NoProfile -Command \"exit [int]((Get-Service Spooler).Status -ne 'Running')\"") != 0 && watch.Elapsed < TimeSpan.FromSeconds(90)) { }
        Assert.Equal(0, Run("powershell.exe", "-NoProfile -Command \"exit [int]((Get-Service Spooler).Status -ne 'Running')\""));
    }

    private static int Run(string program, string arguments, string? password = null)
    {
        var start = new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, program == "powershell.exe" ? @"WindowsPowerShell\v1.0\powershell.exe" : program), arguments)
        { UseShellExecute = false, CreateNoWindow = true, RedirectStandardOutput = true, RedirectStandardError = true, WorkingDirectory = Environment.SystemDirectory };
#pragma warning disable CA1416 // chi chiama ha già controllato che sia Windows
        if (password is not null) (start.UserName, start.PasswordInClearText, start.Domain) = (User, password, Environment.MachineName);
#pragma warning restore CA1416
        using var process = Process.Start(start)!;
        process.OutputDataReceived += (_, e) => Console.WriteLine(e.Data);
        process.ErrorDataReceived += (_, e) => Console.WriteLine(e.Data);
        process.BeginOutputReadLine();
        process.BeginErrorReadLine();
        if (!process.WaitForExit(TimeSpan.FromSeconds(60)))
        {
            process.Kill(true);
            throw new TimeoutException($"{program} non ha finito.");
        }
        return process.ExitCode;
    }
}
