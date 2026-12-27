using System.Collections;
using System.ComponentModel;
using System.Globalization;
using Avalonia.Collections;
using Avalonia.Platform;
using Avalonia.Svg.Skia;

namespace WpfCompat;

/// <summary>Converter behind the data-trigger style classes emitted by port_xaml.py.</summary>
public sealed class TriggerMatch : IValueConverter
{
    public static readonly TriggerMatch Instance = new();

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture) =>
        parameter == null
            ? value == null
            : value != null && string.Equals(value.ToString(), parameter.ToString(), StringComparison.Ordinal);

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture) =>
        BindingOperations.DoNothing;
}

/// <summary>Titles may sit on the frame's top edge, so nothing is clipped to the frame.</summary>
public class GroupBox : HeaderedContentControl
{
    static GroupBox() => ClipToBoundsProperty.OverrideDefaultValue<GroupBox>(false);
}

/// <summary>Accepts the same string/Uri sources as SharpVectors' SvgViewbox.</summary>
public class SvgViewbox : Image
{
    public static new readonly StyledProperty<Uri?> SourceProperty =
        AvaloniaProperty.Register<SvgViewbox, Uri?>(nameof(Source));

    protected override Type StyleKeyOverride => typeof(Image);

    public new Uri? Source { get => GetValue(SourceProperty); set => SetValue(SourceProperty, value); }

    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
    {
        base.OnPropertyChanged(change);
        if (change.Property == SourceProperty)
            base.Source = Source is { } uri ? AssetImages.LoadSvg(uri) : null;
    }
}

public static class AssetImages
{
    public const string Root = "avares://VioletToolBox/";

    /// <summary>Maps WPF pack URIs and relative paths onto Avalonia resources.</summary>
    public static Uri Resolve(Uri uri)
    {
        string raw = uri.OriginalString;
        if (raw.StartsWith("avares:", StringComparison.Ordinal) || (uri.IsAbsoluteUri && uri.IsFile))
            return uri;
        int marker = raw.IndexOf(",,,", StringComparison.Ordinal);
        string path = (marker >= 0 ? raw[(marker + 3)..] : raw).TrimStart('/');
        int component = path.IndexOf(";component/", StringComparison.Ordinal);
        return new Uri(Root + (component >= 0 ? path[(component + 11)..] : path));
    }

    public static Stream Open(Uri uri)
    {
        Uri resolved = Resolve(uri);
        return resolved.IsFile ? File.OpenRead(resolved.LocalPath) : AssetLoader.Open(resolved);
    }

    public static IImage? LoadSvg(Uri uri)
    {
        try
        {
            using Stream stream = Open(uri);
            return new SvgImage { Source = SvgSource.LoadFromStream(stream) };
        }
        catch (Exception ex) when (ex is IOException or InvalidOperationException or System.Xml.XmlException)
        {
            Console.Error.WriteLine($"SVG {uri}: {ex.Message}");
            return null;
        }
    }
}

public static class ColorConverter
{
    public static object ConvertFromString(string value) => Color.Parse(value);
}

public static class Cursors
{
    public static Cursor Hand { get; } = new(StandardCursorType.Hand);
    public static Cursor Arrow { get; } = new(StandardCursorType.Arrow);
    public static Cursor Wait { get; } = new(StandardCursorType.Wait);
    public static Cursor IBeam { get; } = new(StandardCursorType.Ibeam);
    public static Cursor SizeAll { get; } = new(StandardCursorType.SizeAll);
}

public static class DataFormats
{
    public const string FileDrop = "FileDrop";
}

public static class Clipboard
{
    public static void SetText(string text) =>
        UiDispatcher.Wait(async () =>
        {
            if (AppHost.ActiveWindow?.Clipboard is not { } clipboard)
                throw new InvalidOperationException("剪贴板不可用");
            await clipboard.SetTextAsync(text);
            return true;
        });
}

public static class SystemParameters
{
    /// <summary>Usable area of the primary screen in device-independent units.</summary>
    public static Rect WorkArea
    {
        get
        {
            var screen = new Window().Screens.Primary;
            return screen == null ? new Rect(0, 0, 1280, 800) : screen.WorkingArea.ToRect(screen.Scaling);
        }
    }
}

public static class CollectionViewSource
{
    private static readonly System.Runtime.CompilerServices.ConditionalWeakTable<IEnumerable, DataGridCollectionView> Views = new();

    /// <summary>Returns the shared view of a list. Assign it to the control for filters to take effect.</summary>
    public static DataGridCollectionView GetDefaultView(IEnumerable source) =>
        source as DataGridCollectionView ?? Views.GetValue(source, s => new DataGridCollectionView(s));
}

public sealed class RequestNavigateEventArgs(Uri uri) : RoutedEventArgs
{
    public Uri Uri { get; } = uri;
}

public static class CompatExtensions
{
    /// <summary>Null when the name is unknown, including while the window is still being loaded.</summary>
    public static object? FindName(this Control root, string name) =>
        (NameScope.GetNameScope(root) ?? root.FindNameScope())?.Find(name);

    public static object? TryFindResource(this Control root, object key) =>
        root.TryFindResource(key, out object? value) ? value : null;

    public static object FindResource(this Control root, object key) =>
        root.TryFindResource(key) ?? throw new KeyNotFoundException($"资源不存在: {key}");

    /// <summary>Avalonia brushes used here never need freezing.</summary>
    public static void Freeze(this IBrush brush) { }

    public static bool GetDataPresent(this IDataObject data, string format) =>
        format == DataFormats.FileDrop && data.GetFiles()?.Any() == true;

    public static object GetData(this IDataObject data, string format) =>
        data.GetFiles()?.Select(f => f.Path.LocalPath).ToArray() ?? [];

    public static int ClickCount(this PointerEventArgs e) => e is PointerPressedEventArgs p ? p.ClickCount : 1;

    public static bool IsLeftButton(this PointerEventArgs e) => e switch
    {
        PointerReleasedEventArgs released => released.InitialPressMouseButton == MouseButton.Left,
        _ => e.GetCurrentPoint(null).Properties.IsLeftButtonPressed
    };

    public static int SelectionLength(this TextBox box) => Math.Abs(box.SelectionEnd - box.SelectionStart);

    public static void Select(this TextBox box, int start, int length)
    {
        box.SelectionStart = start;
        box.SelectionEnd = start + length;
    }

    /// <summary>Redraws a grid whose items do not announce their own changes, or whose filter needs reapplying.</summary>
    public static void RefreshItems(this DataGrid grid)
    {
        if (grid.ItemsSource is DataGridCollectionView view)
        {
            view.Refresh();
            return;
        }
        IEnumerable? items = grid.ItemsSource;
        if (items == null || items.Cast<object>().FirstOrDefault() is INotifyPropertyChanged)
            return;
        object? selected = grid.SelectedItem;
        grid.ItemsSource = null;
        grid.ItemsSource = items;
        grid.SelectedItem = selected;
    }

    /// <summary>The list behind a grid, whether or not a filter view sits in between.</summary>
    public static IEnumerable? SourceItems(this DataGrid grid) =>
        grid.ItemsSource is DataGridCollectionView view ? view.SourceCollection : grid.ItemsSource;

    public static IEnumerable? SourceItems(this ItemsControl list) => list.ItemsSource;

    public static IEnumerable VisibleItems(this DataGrid grid) => grid.ItemsSource ?? Array.Empty<object>();

    /// <summary>Shows only matching rows. Null shows every row.</summary>
    public static void SetFilter(this DataGrid grid, Func<object, bool>? filter)
    {
        if (grid.ItemsSource == null)
            return;
        DataGridCollectionView view = CollectionViewSource.GetDefaultView(grid.ItemsSource);
        view.Filter = filter;
        if (!ReferenceEquals(grid.ItemsSource, view))
            grid.ItemsSource = view;
        view.Refresh();
    }

    public static void ScrollIntoView(this DataGrid grid, object item) => grid.ScrollIntoView(item, null);

    public static void UnselectAll(this DataGrid grid) => grid.SelectedItems.Clear();

    public static void ScrollToBottom(this ScrollViewer viewer) => viewer.ScrollToEnd();

    public static void ScrollToEnd(this TextBox box) => box.CaretIndex = box.Text?.Length ?? 0;

    public static void AppendText(this TextBox box, string text) => box.Text += text;
}

/// <summary>Raised whenever input may have changed whether a command can run.</summary>
public static class CommandManager
{
    public static event EventHandler? RequerySuggested;
    public static void InvalidateRequerySuggested() => RequerySuggested?.Invoke(null, EventArgs.Empty);
}
