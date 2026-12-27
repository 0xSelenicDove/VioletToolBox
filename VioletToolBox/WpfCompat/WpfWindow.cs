using Avalonia.Controls.ApplicationLifetimes;

namespace WpfCompat;

public enum ResizeMode { NoResize, CanMinimize, CanResize, CanResizeWithGrip }

public enum WindowStyle { None, SingleBorderWindow, ThreeDBorderWindow, ToolWindow }

/// <summary>Avalonia window with the blocking ShowDialog/DialogResult contract the original code expects.</summary>
public class WpfWindow : Window
{
    private bool? _dialogResult;
    private bool _isModal;

    protected override Type StyleKeyOverride => typeof(Window);

    public new Window? Owner { get; set; }

    public bool? DialogResult
    {
        get => _dialogResult;
        set
        {
            _dialogResult = value;
            if (_isModal && value.HasValue)
                Close();
        }
    }

    public ResizeMode ResizeMode
    {
        get => CanResize ? ResizeMode.CanResize : ResizeMode.NoResize;
        set => CanResize = value is ResizeMode.CanResize or ResizeMode.CanResizeWithGrip;
    }

    public WindowStyle WindowStyle
    {
        get => SystemDecorations == SystemDecorations.None ? WindowStyle.None : WindowStyle.SingleBorderWindow;
        set => SystemDecorations = value == WindowStyle.None ? SystemDecorations.None : SystemDecorations.Full;
    }

    public bool AllowsTransparency
    {
        get => TransparencyLevelHint.Contains(WindowTransparencyLevel.Transparent);
        set => TransparencyLevelHint = value ? [WindowTransparencyLevel.Transparent] : [];
    }

    public double Left
    {
        get => Position.X / DesktopScaling;
        set => Position = Position.WithX((int)(value * DesktopScaling));
    }

    public double Top
    {
        get => Position.Y / DesktopScaling;
        set => Position = Position.WithY((int)(value * DesktopScaling));
    }

    public bool? ShowDialog()
    {
        Window? owner = Owner is { IsVisible: true } ? Owner : AppHost.ActiveWindow;
        if (owner == null || ReferenceEquals(owner, this))
            throw new InvalidOperationException("没有可用的主窗口来显示对话框");

        _dialogResult = null;
        _isModal = true;
        try
        {
            UiDispatcher.Wait(async () =>
            {
                await ShowDialog(owner);
                return true;
            });
        }
        finally
        {
            _isModal = false;
        }
        return _dialogResult ?? false;
    }

    public object? FindName(string name) => CompatExtensions.FindName(this, name);

    public object? TryFindResource(object key) => CompatExtensions.TryFindResource(this, key);

    /// <summary>Starts a native window drag for the pointer press being handled.</summary>
    public void DragMove(PointerEventArgs e)
    {
        if (e is PointerPressedEventArgs pressed)
            BeginMoveDrag(pressed);
    }
}

/// <summary>Replacement for System.Windows.Application.Current.</summary>
public sealed class AppHost
{
    public static AppHost Current { get; } = new();

    private static IClassicDesktopStyleApplicationLifetime? Desktop =>
        Avalonia.Application.Current?.ApplicationLifetime as IClassicDesktopStyleApplicationLifetime;

    public Window? MainWindow => Desktop?.MainWindow;

    public IReadOnlyList<Window> Windows => Desktop?.Windows ?? [];

    public static Window? ActiveWindow =>
        Desktop?.Windows.LastOrDefault(w => w.IsActive && w.IsVisible)
        ?? (Desktop?.MainWindow is { IsVisible: true } main ? main : null);

    public void Shutdown() => Desktop?.Shutdown();

    public object? TryFindResource(object key) =>
        Avalonia.Application.Current is { } app && app.TryGetResource(key, null, out object? value) ? value : null;
}
