using SuperExp.Core.Sessions;

namespace SuperExp.Core.Tests;

public class PathRulesTests
{
    [Theory]
    [InlineData(@"C:\S\common\Gioco\bin\g.exe", true)]
    [InlineData(@"c:\s\COMMON\gioco\g.exe", true)]
    [InlineData(@"C:\S\common\Gioco 2\g.exe", false)]
    [InlineData(@"C:\S\steam.exe", false)]
    [InlineData(null, false)]
    public void Riconosce_i_processi_del_gioco(string? exe, bool expected) =>
        Assert.Equal(expected, PathRules.IsInside(exe, @"C:\S\common\Gioco"));
}
