using System.Reflection;
using Avalonia.Headless.XUnit;
using WpfApp1;
using Xunit;

namespace VioletToolBox.Tests;

public class PartitionSpaceTests
{
    private const long Gigabyte = 1L << 30;
    private const string RealPhoneAnswer =
        "137438949376\r\nFilesystem     1K-blocks     Used Available Use% Mounted on\r\n" +
        "/dev/fuse      100992992 38814172  62047748  39% /storage/emulated\r\n";

    [Fact]
    public void ReadsThePartitionSizeAndThePhonesFreeSpace()
    {
        Assert.Equal((137438949376, 62047748L * 1024), PartitionSpace.Parse(RealPhoneAnswer));
    }

    [Theory]
    [InlineData("")]
    [InlineData("error: device offline")]
    [InlineData("blockdev: /dev/block/by-name/x: No such file or directory\n/dev/fuse 100 50 50 50% /storage/emulated")]
    [InlineData("137438949376\ndf: /sdcard: No such file or directory")]
    public void AnUnreadableAnswerGivesNoNumbers(string answer) => Assert.Null(PartitionSpace.Parse(answer));

    [Theory]
    [InlineData(10, 11, 11, null)]
    [InlineData(10, 10, 100, "手机")]
    [InlineData(128, 59, 200, "手机")]
    [InlineData(10, 100, 10, "电脑")]
    public void KeepsAGigabyteFreeOnThePhoneAndTheMac(long partition, long phone, long mac, string? shortOf)
    {
        string? problem = PartitionSpace.Problem(partition * Gigabyte, phone * Gigabyte, mac * Gigabyte);

        if (shortOf is null)
            Assert.Null(problem);
        else
            Assert.Contains(shortOf, problem);
    }

    [AvaloniaTheory]
    [InlineData("win", "手机")]
    [InlineData("boot_a", null)]
    [InlineData("unknown", "无法确认")]
    public async Task AsksThePhoneBeforeCopying(string partition, string? expected)
    {
        string adb = Path.Combine(Environment.GetEnvironmentVariable("ANDROID_HOME")!, "platform-tools", "adb");
        string original = await File.ReadAllTextAsync(adb);
        await File.WriteAllTextAsync(adb, """
            #!/bin/sh
            case "$*" in
              *by-name/win*df*) echo 137438949376 ;;
              *by-name/boot_a*df*) echo 201326592 ;;
              *) exit 0 ;;
            esac
            echo "/dev/fuse 100992992 38814172 62047748 39% /storage/emulated"
            """);
        try
        {
            var window = new MainWindow();
            MethodInfo check = typeof(MainWindow).GetMethod("PartitionSpaceProblemAsync", BindingFlags.Instance | BindingFlags.NonPublic)!;

            string? problem = await (Task<string?>)check.Invoke(window,
                [$"/dev/block/by-name/{partition}", Path.GetTempPath(), CancellationToken.None])!;

            if (expected is null)
                Assert.Null(problem);
            else
                Assert.Contains(expected, problem);
        }
        finally
        {
            await File.WriteAllTextAsync(adb, original);
        }
    }
}
