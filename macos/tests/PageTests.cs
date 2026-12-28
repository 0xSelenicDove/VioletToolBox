using System.Reflection;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.Shapes;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Media;
using Avalonia.Threading;
using Avalonia.VisualTree;
using WpfApp1;
using WpfCompat;
using Xunit;
using Path = System.IO.Path;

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
                SideMenuItem item = Open(window, page);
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

    /// <summary>Modem partitions hold data a phone cannot get back, so their rows must be locked.</summary>
    [AvaloniaFact]
    public async Task ProtectedPartitionsCannotBeSelected()
    {
        var window = new MainWindow { Width = 1200, Height = 780 };
        window.Show();
        await Settle(600);
        Open(window, "FastbootVisualizationButton");
        var protect = Assert.IsAssignableFrom<CheckBox>(window.FindName("ProtectPartitionCheckBox"));
        var grid = Assert.IsAssignableFrom<DataGrid>(window.FindName("PartitionTableDataGrid"));
        protect.IsChecked = true;
        grid.ItemsSource = new System.Collections.ObjectModel.ObservableCollection<PartitionInfo>
        {
            new() { PartitionName = "modemst1", PartitionSize = "2 MB" },
            new() { PartitionName = "boot_a", PartitionSize = "192 MB" }
        };
        await Settle(400);
        Save(window, "Protected");

        Assert.False(Row(grid, "modemst1").IsEnabled);
        Assert.True(Row(grid, "boot_a").IsEnabled);

        Assert.True(Shield(grid, "modemst1").IsVisible);
        Assert.False(Shield(grid, "boot_a").IsVisible);

        protect.IsChecked = false;
        await Settle(100);
        Assert.True(Row(grid, "modemst1").IsEnabled);
    }

    /// <summary>A progress ring starts at the top, so it is rotated; it must turn in place, on top of its track.</summary>
    [AvaloniaFact]
    public async Task ProgressRingsStayOnTheirTracks()
    {
        var window = new MainWindow { Width = 1200, Height = 780 };
        window.Show();
        var rings = new HashSet<Ellipse>();
        foreach (string page in new[] { "HomeButton", "OugaFlashButton" })
        {
            Open(window, page);
            Assert.IsType<Grid>(window.FindName("OugaFlashOverlay")).IsVisible = true; // normally shown only while flashing
            await Settle(400);
            rings.UnionWith(window.GetVisualDescendants().OfType<Ellipse>()
                .Where(ring => ring.StrokeDashArray != null && ring.RenderTransform is RotateTransform && ring.Bounds.Width > 0));
        }

        Assert.Equal(3, rings.Count);
        foreach (Ellipse ring in rings)
        {
            Point centre = ring.TranslatePoint(ring.Bounds.WithX(0).WithY(0).Center, ring.GetVisualParent()!)!.Value;
            Assert.Equal(ring.Bounds.Center.X, centre.X, 1);
            Assert.Equal(ring.Bounds.Center.Y, centre.Y, 1);

            // The line must fit inside the ring's box, and one dash plus one gap must go round exactly once.
            Rect circle = ring.RenderedGeometry!.Bounds;
            Assert.Equal(ring.Bounds.Width, circle.Width + ring.StrokeThickness, 1);
            Assert.All(ring.StrokeDashArray!, length => Assert.True(length >= 0));
            Assert.Equal(Math.PI * circle.Width, ring.StrokeDashArray!.Sum() * ring.StrokeThickness, 0);
        }
    }

    [Theory, InlineData(0), InlineData(43.9), InlineData(100)]
    public void UsageRingsFillInProportion(double percent)
    {
        var usage = new StorageViewModel { StorageUsage = percent, MemoryUsage = percent };
        foreach (var dashes in new[] { usage.StorageDashArray, usage.MemoryDashArray })
            Assert.Equal(percent / 100, dashes[0] / dashes.Sum(), 6);
    }

    /// <summary>A simulated phone answers adb, and its details must reach the home page.</summary>
    [AvaloniaFact]
    public async Task HomePageShowsAConnectedPhone()
    {
        string adb = MacTools.Find("adb");
        string original = File.ReadAllText(adb);
        File.WriteAllText(adb, """
            #!/bin/sh
            case "$*" in
              devices*) printf 'List of devices attached\nTEST1234\tdevice\n';;
              *"getprop ro.product.model"*) echo "Test Phone";;
              *"getprop ro.build.version.release"*) echo 15;;
              *"getprop ro.boot.slot_suffix"*) echo _b;;
              *"getprop ro.boot.flash.locked"*) echo 1;;
              *"command -v su"*) echo /product/bin/su;;
              *getenforce*) echo Enforcing;;
              *"uname -r"*) echo 6.1.75-android14;;
            esac
            """);
        try
        {
            var window = new MainWindow { Width = 1200, Height = 780 };
            window.Show();
            string text = "";
            for (int i = 0; i < 30 && !text.Contains("TEST1234"); i++)
            {
                await Settle(300);
                text = string.Join('|', window.GetVisualDescendants().OfType<TextBlock>().Select(block => block.Text));
            }
            await Settle(1500);
            Save(window, "Connected");
            Assert.Contains("TEST1234", text);
            Assert.Contains(BootloaderState.UnlockedByRoot, text); // says locked, but has root
        }
        finally
        {
            File.WriteAllText(adb, original);
        }
    }

    private static DataGridRow Row(DataGrid grid, string partition) => grid.GetVisualDescendants().OfType<DataGridRow>()
        .Single(row => (row.DataContext as PartitionInfo)?.PartitionName == partition);

    private static SvgViewbox Shield(DataGrid grid, string partition) =>
        Row(grid, partition).GetVisualDescendants().OfType<SvgViewbox>().Single();

    private static SideMenuItem Open(MainWindow window, string page)
    {
        var item = Assert.IsType<SideMenuItem>(window.FindName(page));
        MethodInfo open = typeof(MainWindow).GetMethod("DirectItem_PreviewMouseLeftButtonUp", BindingFlags.Instance | BindingFlags.NonPublic)!;
        open.Invoke(window, new object?[] { item, null });
        return item;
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
