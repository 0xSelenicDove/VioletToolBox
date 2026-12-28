using System.Collections;
using System.Collections.ObjectModel;
using System.Reflection;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.LogicalTree;
using Avalonia.Threading;
using Avalonia.VisualTree;
using WpfApp1;
using WpfCompat;
using Xunit;

namespace VioletToolBox.Tests;

/// <summary>Faults found by using the app with a real phone.</summary>
public class PhoneTestBugTests
{
    private const BindingFlags Private = BindingFlags.Instance | BindingFlags.NonPublic;

    /// <summary>Starting up ends by showing the home page, which would replace a page opened sooner.</summary>
    private const int StartupMilliseconds = 800;

    [AvaloniaTheory]
    [InlineData("AppManagementButton", "AppListDataGrid", "AppPackages")]
    [InlineData("PayloadButton", "PartitionsDataGrid", "_payloadPartitions")]
    [InlineData("OugaFlashButton", "OugaPartitionTableDataGrid", null)]
    public async Task OneClickTicksARowAndASecondUnticksIt(string page, string gridName, string? listField)
    {
        MainWindow window = await OpenPage(page);
        var grid = (DataGrid)window.FindName(gridName)!;
        IList rows = listField is null ? new ObservableCollection<PartitionInfo>() : (IList)Field(window, listField)!;
        object row = Activator.CreateInstance(rows.GetType().GetGenericArguments()[0])!;
        PropertyInfo ticked = row.GetType().GetProperty("IsSelected")!;
        ticked.SetValue(row, false);
        rows.Add(row);
        if (listField is null)
            grid.ItemsSource = rows;
        for (int attempt = 0; attempt < 10 && TickBox(grid) is not { Bounds.Width: > 0 }; attempt++)
            await Settle();

        ClickTickBox(window, grid);
        await Settle();
        Assert.Equal(true, ticked.GetValue(row));

        ClickTickBox(window, grid);
        await Settle();
        Assert.Equal(false, ticked.GetValue(row));
        window.Close();
    }

    [AvaloniaFact]
    public async Task SelectingAllAppsLeavesOutTheOnesASearchHides()
    {
        MainWindow window = await OpenPage("AppManagementButton");
        var apps = (ObservableCollection<AppPackageItem>)Field(window, "AppPackages")!;
        var shown = new AppPackageItem { PackageName = "com.example.shown" };
        var hidden = new AppPackageItem { PackageName = "org.other.hidden" };
        apps.Add(shown);
        apps.Add(hidden);
        Call(window, "ApplyAppPackageFilter", "example");
        await Settle();

        Call(window, "SelectAllAppPackagesCheckBox_Checked", null, new RoutedEventArgs());

        Assert.True(shown.IsSelected);
        Assert.False(hidden.IsSelected);
        window.Close();
    }

    [AvaloniaFact]
    public async Task UninstallingNamesTheAppsAndStopsWhenDeclined()
    {
        MainWindow window = await OpenPage("AppManagementButton");
        var apps = (ObservableCollection<AppPackageItem>)Field(window, "AppPackages")!;
        var app = new AppPackageItem { PackageName = "com.example.keep", IsSelected = true };
        apps.Add(app);

        string question = AnswerNextDialog(window, "否", () =>
            Call(window, "UninstallSelectedAppsButton_Click", null, new RoutedEventArgs()));
        await Settle();

        Assert.Contains("com.example.keep", question);
        Assert.DoesNotContain("需要卸载", ((TextBox)window.FindName("AppManagementLogTextBox")!).Text ?? "");
        window.Close();
    }

    [AvaloniaFact]
    public async Task RepairingAdbSaysWhatItDeletes()
    {
        MainWindow window = await OpenPage("AppManagementButton");

        string question = AnswerNextDialog(window, "否", () => Call(window, "FixAdbButton_Click", null, new RoutedEventArgs()));

        Assert.Contains("/data/local/tmp", question);
        Assert.Contains("删除", question);
        window.Close();
    }

    [AvaloniaFact]
    public async Task ReadingBackFindsTheTickedPartition()
    {
        MainWindow window = await OpenPage("FastbootVisualizationButton");
        var partitions = new ObservableCollection<PartitionInfo> { new() { PartitionName = "boot_a", IsSelected = true } };
        ((DataGrid)window.FindName("PartitionTableDataGrid")!).ItemsSource = CollectionViewSource.GetDefaultView(partitions);

        var ticked = Assert.IsAssignableFrom<IEnumerable<PartitionInfo>>(Call(window, "TickedPartitions"));

        Assert.Equal("boot_a", Assert.Single(ticked).PartitionName);
        window.Close();
    }

    [AvaloniaFact]
    public async Task UntouchedTextBoxesAreEmptyRatherThanNull()
    {
        MainWindow window = await OpenPage("AppManagementButton");

        Assert.DoesNotContain(window.GetLogicalDescendants().OfType<TextBox>(), box => box.Text is null);
        Assert.Empty(Assert.IsAssignableFrom<IEnumerable>(Call(window, "ParseVioletDownloadHeaders")));
        window.Close();
    }

    [AvaloniaFact]
    public async Task ReadingAnEdlPartitionTableSaysMacIsNotSupported()
    {
        MainWindow window = await OpenPage("AppManagementButton");

        Call(window, "EdlReadGptButton_Click", null, new RoutedEventArgs());
        await Settle();

        FlowDocument written = ((RichTextBox)window.FindName("EdlLogTextBox")!).Document;
        string log = new TextRange(written.ContentStart, written.ContentEnd).Text;
        Assert.Contains("macOS", log);
        Assert.DoesNotContain("请先选择引导", log);
        window.Close();
    }

    [AvaloniaFact]
    public void PressingADisabledControlDoesNotEndTheWait()
    {
        bool finished = UiDispatcher.Wait(async () =>
        {
            Dispatcher.UIThread.Post(() => throw new ElementNotEnabledException());
            await Task.Delay(200);
            return true;
        });

        Assert.True(finished);
    }

    private static async Task<MainWindow> OpenPage(string page)
    {
        var window = new MainWindow { Width = 1200, Height = 780 };
        window.Show();
        await Settle(StartupMilliseconds);
        Call(window, "DirectItem_PreviewMouseLeftButtonUp", window.FindName(page), null);
        await Settle();
        return window;
    }

    private static CheckBox? TickBox(DataGrid grid) => grid.GetVisualDescendants().OfType<DataGridRow>().FirstOrDefault()?
        .GetVisualDescendants().OfType<CheckBox>().FirstOrDefault();

    private static void ClickTickBox(Window window, DataGrid grid)
    {
        CheckBox box = TickBox(grid)!;
        Point centre = box.TranslatePoint(new Point(box.Bounds.Width / 2, box.Bounds.Height / 2), window)!.Value;
        window.MouseMove(centre);
        window.MouseDown(centre, MouseButton.Left);
        window.MouseUp(centre, MouseButton.Left);
    }

    /// <summary>Runs an action that opens a message box, presses the named button and returns the message.</summary>
    private static string AnswerNextDialog(Window main, string answer, Action action)
    {
        string message = "";
        using IDisposable watch = Window.WindowOpenedEvent.AddClassHandler<Window>((dialog, _) =>
        {
            if (dialog == main)
                return;
            Dispatcher.UIThread.Post(() =>
            {
                message = string.Concat(dialog.GetLogicalDescendants().OfType<SelectableTextBlock>().Select(t => t.Text));
                dialog.GetLogicalDescendants().OfType<Button>().Single(b => Equals(b.Content, answer))
                    .RaiseEvent(new RoutedEventArgs(Button.ClickEvent));
            });
        });
        action();
        return message;
    }

    private static object? Field(MainWindow window, string name) =>
        (typeof(MainWindow).GetField(name, Private | BindingFlags.Public)
            ?? throw new MissingFieldException(name)).GetValue(window);

    private static object? Call(MainWindow window, string name, params object?[] arguments) =>
        (typeof(MainWindow).GetMethod(name, Private) ?? throw new MissingMethodException(name)).Invoke(window, arguments);

    private static async Task Settle(int milliseconds = 300)
    {
        await Task.Delay(milliseconds);
        Dispatcher.UIThread.RunJobs();
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
    }
}
