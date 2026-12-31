using SuperExp.Core.Xbox;

namespace SuperExp.Core.Tests;

public class MicrosoftStoreTests
{
    private static string Page(string images, string date = "2015-07-14T18:40:34.4904286Z") => $$"""
        {"Products":[{
          "LocalizedProperties":[{"ProductTitle":"Rotta polare","DeveloperName":"Nevaio","PublisherName":"Studio Perielio","ShortDescription":"","ProductDescription":"Guida il branco.\r\nPoi il resto.","Images":[{{images}}]}],
          "MarketProperties":[{"OriginalReleaseDate":"{{date}}"}],
          "Properties":{"Categories":["Racing & flying","Nuova categoria"]}
        }]}
        """;

    private static string Image(string purpose, int width, int height, string uri = "//store-images.s-microsoft.com/image/a") =>
        $$"""{"ImagePurpose":"{{purpose}}","Width":{{width}},"Height":{{height}},"Uri":"{{uri}}"}""";

    [Fact]
    public void Legge_la_scheda_in_italiano()
    {
        var data = MicrosoftStore.Parse(Page(""))!;
        var info = data.Info!;
        Assert.Equal("Rotta polare", data.StoreTitle);
        Assert.Equal(["Nevaio"], info.Developers);
        Assert.Equal(["Studio Perielio"], info.Publishers);
        Assert.Equal(["Corse e volo", "Nuova categoria"], info.Genres);
        Assert.Equal("14 lug 2015", info.ReleaseDate);
        Assert.Equal("Guida il branco.", info.Description);
        Assert.Null(info.Metacritic);
    }

    [Fact]
    public void Una_data_di_comodo_non_si_mostra() => Assert.Null(MicrosoftStore.Parse(Page("", "9998-12-30T00:00:00.0000000Z"))!.Info!.ReleaseDate);

    [Fact]
    public void Sceglie_locandina_e_sfondo_e_li_chiede_della_misura_giusta()
    {
        var data = MicrosoftStore.Parse(Page(string.Join(',', Image("Logo", 300, 300), Image("BrandedKeyArt", 584, 800), Image("Poster", 1440, 2160), Image("Screenshot", 1920, 1080), Image("SuperHeroArt", 3840, 2160))))!;
        Assert.Equal("https://store-images.s-microsoft.com/image/a?w=1200&q=90&format=jpg", data.CoverUrl);
        Assert.Equal("https://store-images.s-microsoft.com/image/a?w=2560&q=90&format=jpg", data.HeroUrl);
    }

    [Fact]
    public void Senza_locandina_vera_usa_la_migliore_alternativa_e_non_la_ingrandisce()
    {
        var data = MicrosoftStore.Parse(Page(string.Join(',', Image("BrandedKeyArt", 584, 800), Image("Screenshot", 1920, 1080))))!;
        Assert.StartsWith("https://store-images.s-microsoft.com/image/a?w=584&", data.CoverUrl);
        Assert.Contains("w=1920&", data.HeroUrl);
    }

    [Theory]
    [InlineData("""{"Products":[]}""")]
    [InlineData("{}")]
    [InlineData("non json")]
    public void Un_gioco_che_non_c_e_vale_nessuna_scheda(string json) => Assert.Null(MicrosoftStore.Parse(json));
}
