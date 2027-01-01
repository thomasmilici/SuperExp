using System.Diagnostics;
using SuperExp.Servizio;

namespace SuperExp.App;

internal static class Program
{
    /// <summary>Uno per ogni sessione di Windows: due utenti collegati non si disturbano.</summary>
    private static readonly string Scope = $"superexp-{Process.GetCurrentProcess().SessionId}";

    public static string BridgePipe => Scope + "-ponte";

    /// <summary>Comando con cui Apollo apre il ponte.</summary>
    public static string BridgeCommand => $"\"{Environment.ProcessPath}\" ponte";

    [STAThread]
    private static int Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        try
        {
            return args switch
            {
                [] => RunAgent(visible: true),
                ["--nascosto"] => RunAgent(visible: false),
                ["ponte"] => RunBridge(),
                ["prepara"] => (int)Setup.RunAsync().GetAwaiter().GetResult(),
                ["password-apollo", var salt, var seal] => (int)Setup.SetPassword(salt, seal),
                _ => 2, // nessun altro argomento è previsto
            };
        }
        catch (Exception e)
        {
            Log.Write($"Errore: {e}");
            return 1;
        }
    }

    private static int RunAgent(bool visible)
    {
        using var show = new EventWaitHandle(false, EventResetMode.AutoReset, Scope + "-mostra", out var first);
        if (!first)
        {
            if (visible) show.Set();
            return 0;
        }
        using var agent = new Agent(show, visible);
        Application.Run(agent);
        return 0;
    }

    private static int RunBridge()
    {
        Log.Write("Ponte aperto da Apollo.");
        // Se SuperExp non è attivo si apre adesso; se lo è già, questa seconda copia termina da sola.
        Process.Start(new ProcessStartInfo(Environment.ProcessPath!) { ArgumentList = { "--nascosto" } })?.Dispose();
        var outcome = BridgeClient.RunAsync(BridgePipe, TimeSpan.FromSeconds(20), BridgeClient.MinimumLife).GetAwaiter().GetResult();
        Log.Write($"Ponte chiuso, esito {outcome}.");
        return outcome;
    }
}
