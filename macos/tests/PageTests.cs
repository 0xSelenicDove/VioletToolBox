using System.Reflection;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;
using WpfApp1;
using WpfCompat;
using Xunit;

namespace VioletToolBox.Tests;

public class PageTests
{
    public static readonly string[] Pages =
    [
        "HomeButton", "ScreenMirrorButton", "BasicFlashButton", "FastbootVisualizationButton", "OugaFlashButton",
        "EdlFlashButton", "ColorOSAssistantButton", "HiddenEnvironmentButton", "VioletDownload", "SystemZoneButton",
        "AutorootButton", "AppManagementButton", "AndroidGeneralButton", "PayloadButton", "BackupAssistantButton",
        "DownloadZoneButton", "RomDownload", "AboutToolButton"
    ];

    /// <summary>One window visits every page, as a user would. Set SHOTS to a folder to keep pictures.</summary>
    [AvaloniaFact]
    public async Task EveryPageOpens()
    {
        var window = new MainWindow { Width = 1200, Height = 780 };
        window.Show();
        await Settle(900);

        var failures = new List<string>();
        foreach (string page in Pages)
        {
            try
            {
                var item = Assert.IsType<SideMenuItem>(window.FindName(page));
                MethodInfo open = typeof(MainWindow).GetMethod("DirectItem_PreviewMouseLeftButtonUp", BindingFlags.Instance | BindingFlags.NonPublic)!;
                open.Invoke(window, new object?[] { item, null });
                await Settle(250);
                Assert.True(item.IsSelected);
                Save(window, page);
            }
            catch (Exception ex)
            {
                failures.Add($"{page}: {(ex as TargetInvocationException)?.InnerException ?? ex}");
            }
        }
        Assert.True(failures.Count == 0, string.Join("\n\n", failures));
    }

    private static async Task Settle(int milliseconds)
    {
        await Task.Delay(milliseconds);
        Dispatcher.UIThread.RunJobs();
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
    }

    private static void Save(Window window, string name)
    {
        if (Environment.GetEnvironmentVariable("SHOTS") is { Length: > 0 } folder)
            window.CaptureRenderedFrame()?.Save(Path.Combine(Directory.CreateDirectory(folder).FullName, name + ".png"));
    }
}
