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
                ["schede"] => ShowCards(),
                ["ponte", var id] => RunBridge(id),
                _ => Fail("Uso: superexp-prova giochi | superexp-prova schede | superexp-prova ponte <numero del gioco Steam>"),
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

    private static int ShowCards()
    {
        var root = SteamRoot();
        using var web = new HttpClient { Timeout = TimeSpan.FromSeconds(10) };
        var store = new SteamStore(web);
        foreach (var game in SteamLibrary.Scan(root))
        {
            var art = SteamArtwork.Find(root, game.AppId);
            Log.Write($"{game.Title}: locandina {(art.Cover is null ? "assente" : "trovata")}, sfondo {(art.Hero is null ? "assente" : "trovato")}, logo {(art.Logo is null ? "assente" : "trovato")}");
            Log.Write(store.GetAsync(game.AppId).GetAwaiter().GetResult() is { } info
                ? $"    {string.Join(", ", info.Developers)} | {info.ReleaseDate} | {string.Join(", ", info.Genres)} | Metacritic {info.Metacritic?.ToString() ?? "assente"}"
                : "    scheda non disponibile");
        }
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

    private static IReadOnlyList<SteamGame> Library() => SteamLibrary.Scan(SteamRoot());

    private static string SteamRoot()
    {
        var root = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam", "SteamPath", null) as string
            ?? throw new InvalidOperationException("Steam non risulta installato per questo utente.");
        return Path.GetFullPath(root);
    }

    private static int Fail(string message)
    {
        Log.Write(message);
        return 1;
    }
}
