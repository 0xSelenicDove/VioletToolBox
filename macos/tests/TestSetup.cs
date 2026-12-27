using System.Runtime.CompilerServices;
using Avalonia;
using Avalonia.Headless;
using VioletToolBox.Tests;

[assembly: AvaloniaTestApplication(typeof(TestSetup))]
[assembly: Xunit.CollectionBehavior(DisableTestParallelization = true)]

namespace VioletToolBox.Tests;

public static class TestSetup
{
    /// <summary>Runs the real app without a screen, drawing with the same renderer.</summary>
    public static AppBuilder BuildAvaloniaApp() => WpfApp1.App.UseChineseFont(AppBuilder.Configure<WpfApp1.App>()
        .UseSkia()
        .UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false }));

    /// <summary>Keeps tests away from the network counter and from any connected phone.</summary>
    [ModuleInitializer]
    internal static void ReplaceExternalPrograms()
    {
        System.Text.Encoding.RegisterProvider(System.Text.CodePagesEncodingProvider.Instance);
        string stubs = Directory.CreateTempSubdirectory("violet-stubs").FullName;
        foreach (string name in new[] { "curl", "adb", "fastboot" })
        {
            string path = Path.Combine(stubs, name);
            File.WriteAllText(path, "#!/bin/sh\nexit 0\n");
            File.SetUnixFileMode(path, UnixFileMode.UserRead | UnixFileMode.UserExecute | UnixFileMode.UserWrite);
        }
        string sdk = Directory.CreateDirectory(Path.Combine(stubs, "platform-tools")).FullName;
        foreach (string name in new[] { "adb", "fastboot" })
            File.Move(Path.Combine(stubs, name), Path.Combine(sdk, name));
        Environment.SetEnvironmentVariable("ANDROID_HOME", stubs);
        Environment.SetEnvironmentVariable("PATH", $"{stubs}:{sdk}:/usr/bin:/bin:/usr/sbin:/sbin");
    }
}
