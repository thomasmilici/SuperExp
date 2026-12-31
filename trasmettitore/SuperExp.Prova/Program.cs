using System.Runtime.InteropServices;
using Microsoft.Win32;
using SuperExp.Core.Steam;

namespace SuperExp.Prova;

internal static partial class Program
{
    [LibraryImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool AttachConsole(int processId);

    [STAThread]
    private static int Main(string[] args)
    {
        AttachConsole(-1);
        ApplicationConfiguration.Initialize();
        try
        {
            return args switch
            {
                ["giochi"] => ListGames(),
                ["ponte", var id] => RunBridge(id),
                _ => Fail("Uso: superexp-prova giochi | superexp-prova ponte <numero del gioco Steam>"),
            };
        }
        catch (Exception e)
        {
            return Fail($"Errore: {e}");
        }
    }

    private static int ListGames()
    {
        foreach (var game in Library())
            Log.Write($"{game.AppId,8}  {game.Title}");
        return 0;
    }

    private static int RunBridge(string id)
    {
        var game = uint.TryParse(id, out var appId) ? Library().FirstOrDefault(g => g.AppId == appId) : null;
        if (game is null) return Fail($"Il gioco {id} non è tra quelli installati con Steam.");
        using var cover = new Cover(game);
        Application.Run(cover);
        return cover.ExitCode;
    }

    private static IReadOnlyList<SteamGame> Library()
    {
        var root = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) as string
            ?? throw new InvalidOperationException("Steam non risulta installato per questo utente.");
        return SteamLibrary.Scan(Path.GetFullPath(root));
    }

    private static int Fail(string message)
    {
        Log.Write(message);
        return 1;
    }
}
