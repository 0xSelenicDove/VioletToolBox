using WpfApp1;
using Xunit;

namespace VioletToolBox.Tests;

public class BootloaderStateTests
{
    [Theory]
    [InlineData("1", "", "", "", BootloaderState.Unlocked)]
    [InlineData("0", "", "", "", BootloaderState.Locked)]
    [InlineData("", "0\n", "", "", BootloaderState.Unlocked)]
    [InlineData("\n", "1\n", "locked", "\n", BootloaderState.Locked)]
    [InlineData("", "", "unlocked", "", BootloaderState.Unlocked)]
    [InlineData("", "", "", "", BootloaderState.Unknown)]
    [InlineData("", "", "", "/system/bin/su", BootloaderState.Unknown)]
    [InlineData("", "1", "locked", "/product/bin/su\n\n", BootloaderState.UnlockedByRoot)]
    [InlineData("", "0", "unlocked", "/product/bin/su", BootloaderState.Unlocked)]
    [InlineData("", "1", "locked", "sh: su: not found", BootloaderState.Locked)]
    [InlineData("", "1", "locked", "error: device offline", BootloaderState.Locked)]
    public void DescribeTrustsRootOverALockedProperty(string unlocked, string flashLocked, string state, string root, string expected) =>
        Assert.Equal(expected, BootloaderState.Describe(unlocked, flashLocked, state, root));
}
