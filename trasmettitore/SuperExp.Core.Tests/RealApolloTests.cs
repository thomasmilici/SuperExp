using System.Diagnostics;
using SuperExp.Core.Apollo;

namespace SuperExp.Core.Tests;

/// <summary>
/// Prova con Apollo e Moonlight veri, appena installati. Parte solo se SUPEREXP_APOLLO è impostata: crea la password
/// di Apollo e abbina due dispositivi, quindi va fatta solo su un PC usa e getta. La esegue GitHub Actions.
/// </summary>
public sealed class RealApolloTests
{
    private const string Moonlight = @"C:\Program Files\Moonlight Game Streaming\Moonlight.exe";

    [Fact]
    public async Task Su_un_PC_nuovo_Moonlight_si_abbina_da_solo_e_puo_avviare()
    {
        if (Environment.GetEnvironmentVariable("SUPEREXP_APOLLO") is null) return;
        ApolloLogin? saved = null;
        using var http = new HttpClient(new HttpClientHandler
        {
            UseCookies = false,
            AllowAutoRedirect = false,
            ServerCertificateCustomValidationCallback = (request, _, _, _) => request.RequestUri!.IsLoopback,
        }) { BaseAddress = new Uri("https://127.0.0.1:47990"), Timeout = TimeSpan.FromSeconds(8) };
        var web = new ApolloWeb(http, () => saved, l => saved = l);

        var access = ApolloAccess.Unavailable;
        for (var i = 0; i < 30 && access == ApolloAccess.Unavailable; i++, await Task.Delay(1000)) access = await web.OpenAsync();
        Assert.Equal(ApolloAccess.Ready, access);
        Assert.Equal(ApolloAccess.Ready, await web.OpenAsync());
        Assert.NotEqual(0, await ListAsync());

        using var pairing = Process.Start(Moonlight, ["pair", "127.0.0.1", "--pin", "4821"]);
        var outcome = PinOutcome.NotAskedYet;
        for (var i = 0; i < 40 && outcome == PinOutcome.NotAskedYet; i++, await Task.Delay(700)) outcome = await web.SendPinAsync("4821", "TV");
        Assert.Equal(PinOutcome.Accepted, outcome);
        for (var i = 0; i < 10 && await ListAsync() != 0; i++) await Task.Delay(500);
        pairing.Kill();
        Assert.Equal(0, await ListAsync());
    }

    private static async Task<int> ListAsync()
    {
        using var list = Process.Start(Moonlight, ["list", "127.0.0.1"]);
        await list.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(40));
        return list.ExitCode;
    }
}
