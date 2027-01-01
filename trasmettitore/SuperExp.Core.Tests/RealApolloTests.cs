using System.Diagnostics;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using SuperExp.Core.Apollo;

namespace SuperExp.Core.Tests;

/// <summary>
/// Prova con Apollo e Moonlight veri, appena installati. Parte solo se SUPEREXP_APOLLO indica SuperExp.exe: crea la password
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

        // "Non la ricordo": la password cambia, il dispositivo abbinato resta con gli stessi permessi e può ancora giocare.
        var before = await PermissionsAsync(http, saved!);
        Assert.Equal("117448448", before.Split(' ')[1]);
        var old = saved;
        var (login, salt, seal) = ApolloPassword.Create();
        using (var renew = Process.Start(Environment.GetEnvironmentVariable("SUPEREXP_APOLLO")!, ["password-apollo", salt, seal]))
        {
            await renew.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(90));
            Assert.Equal(0, renew.ExitCode);
        }
        access = ApolloAccess.Unavailable;
        for (var i = 0; i < 30 && access == ApolloAccess.Unavailable; i++, await Task.Delay(1000)) access = await web.UseAsync(login);
        Assert.Equal(ApolloAccess.Ready, access);
        Assert.Equal(login, saved);
        Assert.Equal(before, await PermissionsAsync(http, login));
        Assert.Equal(0, await ListAsync());
        Assert.Equal(ApolloAccess.NeedsPassword, await web.UseAsync(old!));
    }

    private static async Task<string> PermissionsAsync(HttpClient http, ApolloLogin login)
    {
        using var entered = await http.PostAsync("/api/login", new StringContent(JsonSerializer.Serialize(new { username = login.Name, password = login.Password }), Encoding.UTF8, "application/json"));
        using var request = new HttpRequestMessage(HttpMethod.Get, "/api/clients/list");
        request.Headers.Add("Cookie", entered.Headers.GetValues("Set-Cookie").First().Split(';')[0]);
        using var reply = await http.SendAsync(request);
        var client = Assert.Single(JsonNode.Parse(await reply.Content.ReadAsStringAsync())!["named_certs"]!.AsArray())!;
        return $"{client["uuid"]} {client["perm"]}";
    }

    private static async Task<int> ListAsync()
    {
        using var list = Process.Start(Moonlight, ["list", "127.0.0.1"]);
        await list.WaitForExitAsync().WaitAsync(TimeSpan.FromSeconds(40));
        return list.ExitCode;
    }
}
