using SuperExp.Core.Steam;

namespace SuperExp.Core.Tests;

public class SteamAssetsTests
{
    private static string Page(string assets) => $$$"""{"response":{"store_items":[{"appid":7,"success":1,"assets":{"asset_url_format":"steam/apps/7/${FILENAME}?t=9",{{{assets}}}}}]}}""";

    [Fact]
    public void Preferisce_le_immagini_grandi() => Assert.Equal(
        ("https://shared.steamstatic.com/store_item_assets/steam/apps/7/a/c_2x.jpg?t=9", "https://shared.steamstatic.com/store_item_assets/steam/apps/7/h.jpg?t=9"),
        SteamAssets.Parse(Page("""  "library_capsule":"a/c.jpg","library_capsule_2x":"a/c_2x.jpg","library_hero":"h.jpg" """)));

    [Theory]
    [InlineData("""{"response":{}}""")]
    [InlineData("""{"response":{"store_items":[{"appid":7,"success":2}]}}""")]
    [InlineData("rotto")]
    public void Senza_risposta_non_ci_sono_immagini(string json) => Assert.Equal((null, null), SteamAssets.Parse(json));
}
