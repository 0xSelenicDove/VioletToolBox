using Avalonia.LogicalTree;

namespace WpfCompat;

public static class LogicalTreeHelper
{
    /// <summary>Logical children plus text runs, which WPF also reports as logical children.</summary>
    public static IEnumerable<object> GetChildren(AvaloniaObject node)
    {
        IEnumerable<object> children = node is ILogical logical ? logical.GetLogicalChildren() : [];
        InlineCollection? inlines = node switch
        {
            TextBlock text => text.Inlines,
            Span span => span.Inlines,
            _ => null
        };
        return inlines == null ? children.ToList() : children.Concat(inlines).Distinct().ToList();
    }
}

public static class VisualTreeHelper
{
    public static int GetChildrenCount(AvaloniaObject node) => node is Visual v ? v.GetVisualChildren().Count() : 0;
    public static Visual GetChild(AvaloniaObject node, int index) => ((Visual)node).GetVisualChildren().ElementAt(index);
    public static Visual? GetParent(AvaloniaObject node) => (node as Visual)?.GetVisualParent();
}

public static class LocalValues
{
    public static bool IsDataBound(AvaloniaObject owner, AvaloniaProperty property) =>
        BindingOperations.GetBindingExpressionBase(owner, property) != null;

    /// <summary>The explicitly set value, or UnsetValue when the property comes from a style or default.</summary>
    public static object? ReadLocalValue(this AvaloniaObject owner, AvaloniaProperty property) =>
        owner.IsSet(property) ? owner.GetValue(property) : AvaloniaProperty.UnsetValue;
}

/// <summary>Small timer-driven animation for the few places that animated a value from code.</summary>
public sealed class Tween
{
    private static readonly TimeSpan SmoothInterval = TimeSpan.FromMilliseconds(16);
    /// <summary>Endless effects run slower so an idle window stays light on the CPU.</summary>
    private static readonly TimeSpan IdleInterval = TimeSpan.FromMilliseconds(100);
    private readonly DispatcherTimer _timer = new(DispatcherPriority.Render);
    private EventHandler? _tick;

    public void Stop()
    {
        _timer.Stop();
        if (_tick != null)
            _timer.Tick -= _tick;
        _tick = null;
    }

    public void Start(double from, double to, TimeSpan duration, Action<double> apply, bool repeat = false,
        bool autoReverse = false, bool easeOut = false)
    {
        Stop();
        var clock = System.Diagnostics.Stopwatch.StartNew();
        _tick = (_, _) =>
        {
            double t = clock.Elapsed / duration;
            if (!repeat && t >= 1)
            {
                Stop();
                apply(to);
                return;
            }
            double cycle = autoReverse ? 1 - Math.Abs(t % 2 - 1) : Math.Min(1, repeat ? t % 1 : t);
            apply(from + (to - from) * (easeOut ? 1 - (1 - cycle) * (1 - cycle) : cycle));
        };
        _timer.Tick += _tick;
        apply(from);
        _timer.Interval = repeat ? IdleInterval : SmoothInterval;
        _timer.Start();
    }
}
