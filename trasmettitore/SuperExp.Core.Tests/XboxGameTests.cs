using SuperExp.Core.Xbox;

namespace SuperExp.Core.Tests;

public sealed class XboxGameTests
{
    private const string Id = "Studio.Gioco_8wekyb3d8bbwe!Gioco1";

    [Fact]
    public void Riconosce_pacchetto_e_comando_di_avvio()
    {
        var game = XboxGame.Create(Id, "Gioco")!;
        Assert.Equal("xbox:Studio.Gioco_8wekyb3d8bbwe", game.Id);
        Assert.Equal("Studio.Gioco_8wekyb3d8bbwe", game.PackageFamily);
        Assert.Equal(@"shell:AppsFolder\Studio.Gioco_8wekyb3d8bbwe!Gioco1", game.LaunchTarget);
    }

    [Theory]
    [InlineData("")]
    [InlineData("Studio.Gioco_8wekyb3d8bbwe")]
    [InlineData("Studio.Gioco!Gioco1")]
    [InlineData("Studio.Gioco_8wekyb3d8bbwe!")]
    [InlineData(@"..\Studio.Gioco_8wekyb3d8bbwe!Gioco1")]
    [InlineData("Studio.Gioco_8wekyb3d8bbwe!Gioco1 /altro")]
    [InlineData("Studio.Gioco_8wekyb3d8bbwe!Gioco1\n")]
    public void Rifiuta_identificativi_che_non_sono_di_un_app(string id) => Assert.Null(XboxGame.Create(id, "Gioco"));

    [Fact]
    public void Senza_titolo_non_e_un_gioco_da_mostrare() => Assert.Null(XboxGame.Create(Id, " "));
}
