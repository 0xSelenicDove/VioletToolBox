using WpfApp1;
using Xunit;

namespace VioletToolBox.Tests;

public sealed class MacHelperTests : IDisposable
{
    private readonly string _folder = Directory.CreateTempSubdirectory("violet-test").FullName;

    public void Dispose() => Directory.Delete(_folder, true);

    [Fact]
    public void FindPrefersEarlierFoldersAndKnowsMacNames()
    {
        string first = Directory.CreateDirectory(Path.Combine(_folder, "first")).FullName;
        string second = Directory.CreateDirectory(Path.Combine(_folder, "second")).FullName;
        File.WriteAllText(Path.Combine(second, "7zz"), "");
        File.WriteAllText(Path.Combine(second, "adb"), "");
        File.WriteAllText(Path.Combine(first, "adb"), "");

        Assert.Equal(Path.Combine(first, "adb"), MacTools.Find("adb.exe", [first, second]));
        Assert.Equal(Path.Combine(second, "7zz"), MacTools.Find("7z", [first, second]));
    }

    [Fact]
    public void FindPointsAtTheUserFolderWhenAToolIsMissing()
    {
        string path = MacTools.Find("magiskboot", [_folder]);

        Assert.False(File.Exists(path));
        Assert.Equal(Path.Combine(AppPaths.Data, "tools", "magiskboot"), path);
    }

    [Fact]
    public void DriveForUsesTheClosestExistingFolder() =>
        Assert.Equal(new DriveInfo(_folder).TotalSize, AppPaths.DriveFor(Path.Combine(_folder, "new", "super.img")).TotalSize);

    [Fact]
    public void ParseReportsOnlyDevicesInEmergencyDownloadMode()
    {
        const string registry = """
            +-o Keyboard@01100000  <class IOUSBHostDevice>
                "idVendor" = 1452
                "idProduct" = 36872
                "locationID" = 17825792
            +-o QUSB_BULK@01200000  <class IOUSBHostDevice>
                "idProduct" = 36872
                "locationID" = 18874368
                "idVendor" = 1478
            """;

        (string id, string name) = Assert.Single(EdlUsb.Parse(registry));

        Assert.Equal("USB-01200000", id);
        Assert.Contains("9008", name);
    }

    [Fact]
    public void EdlTransportIsBlocked()
    {
        Assert.Throws<PlatformNotSupportedException>(() => EdlUsb.OpenPort("USB-01200000"));
        Assert.Throws<PlatformNotSupportedException>(() => EdlUsb.RequireTool("fh_loader"));
    }

    [Fact]
    public void ShellScriptForFindsTheScriptBesideTheBatchFile()
    {
        string script = Path.Combine(_folder, "flash_all.sh");
        File.WriteAllText(script, "");

        Assert.Equal(script, MacShell.ShellScriptFor(Path.Combine(_folder, "flash_all.bat")));
        Assert.Null(MacShell.ShellScriptFor(Path.Combine(_folder, "flash_all_lock.bat")));
    }

    [Fact]
    public async Task ReplaceKernelPutsTheNewKernelIntoTheImage()
    {
        // Stand-in for magiskboot: "unpack" writes the old kernel, "repack" writes whatever kernel is there now.
        string tool = Script("case $1 in unpack) echo old > kernel;; repack) cp kernel \"$3\";; esac");
        string boot = Path.Combine(_folder, "boot.img"), output = Path.Combine(_folder, "boot-new.img");
        File.WriteAllText(boot, "boot");
        File.WriteAllText(Path.Combine(_folder, "Image"), "new kernel");

        await MacShell.ReplaceKernelAsync(tool, _folder, boot, output, _ => { });

        Assert.Equal("new kernel", File.ReadAllText(output));
    }

    [Fact]
    public async Task ReplaceKernelStopsWhenUnpackingFails()
    {
        string tool = Script("exit 3");
        File.WriteAllText(Path.Combine(_folder, "Image"), "new kernel");
        string output = Path.Combine(_folder, "boot-new.img");

        await Assert.ThrowsAsync<InvalidOperationException>(() =>
            MacShell.ReplaceKernelAsync(tool, _folder, Path.Combine(_folder, "boot.img"), output, _ => { }));
        Assert.False(File.Exists(output));
    }

    private string Script(string body)
    {
        string path = Path.Combine(_folder, "magiskboot");
        File.WriteAllText(path, "#!/bin/sh\n" + body + "\n");
        File.SetUnixFileMode(path, UnixFileMode.UserRead | UnixFileMode.UserWrite | UnixFileMode.UserExecute);
        return path;
    }
}
