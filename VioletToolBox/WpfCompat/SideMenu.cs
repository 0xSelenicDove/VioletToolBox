namespace WpfCompat;

public sealed class FunctionEventArgs<T>(T info) : EventArgs
{
    public T Info { get; } = info;
}

/// <summary>Counterparts of HandyControl's side menu classes, limited to what the main window uses.</summary>
public class SimpleItemsControl : ItemsControl
{
    protected override Type StyleKeyOverride => typeof(ItemsControl);
}

public class HeaderedSimpleItemsControl : HeaderedItemsControl;

public class SideMenu : SimpleItemsControl
{
    public string ExpandMode { get; set; } = "Freedom";

    public event EventHandler<FunctionEventArgs<object>>? SelectionChanged;

    internal void RaiseSelected(SideMenuItem item) => SelectionChanged?.Invoke(this, new FunctionEventArgs<object>(item));

    protected override bool NeedsContainerOverride(object? item, int index, out object? recycleKey)
    {
        recycleKey = null;
        return item is not SideMenuItem;
    }
}

public class SideMenuItem : HeaderedSimpleItemsControl
{
    public static readonly StyledProperty<object?> IconProperty =
        AvaloniaProperty.Register<SideMenuItem, object?>(nameof(Icon));

    public static readonly StyledProperty<bool> IsSelectedProperty =
        AvaloniaProperty.Register<SideMenuItem, bool>(nameof(IsSelected));

    public static readonly StyledProperty<bool> IsExpandedProperty =
        AvaloniaProperty.Register<SideMenuItem, bool>(nameof(IsExpanded), true);

    static SideMenuItem()
    {
        IsSelectedProperty.Changed.AddClassHandler<SideMenuItem>((item, e) =>
            item.PseudoClasses.Set(":selected", e.GetNewValue<bool>()));
        IsExpandedProperty.Changed.AddClassHandler<SideMenuItem>((item, e) =>
            item.PseudoClasses.Set(":collapsed", !e.GetNewValue<bool>()));
    }

    protected override Type StyleKeyOverride => typeof(SideMenuItem);

    public object? Icon { get => GetValue(IconProperty); set => SetValue(IconProperty, value); }
    public bool IsSelected { get => GetValue(IsSelectedProperty); set => SetValue(IsSelectedProperty, value); }
    public bool IsExpanded { get => GetValue(IsExpandedProperty); set => SetValue(IsExpandedProperty, value); }

    protected override bool NeedsContainerOverride(object? item, int index, out object? recycleKey)
    {
        recycleKey = null;
        return item is not SideMenuItem;
    }

    protected override void OnPointerPressed(PointerPressedEventArgs e)
    {
        base.OnPointerPressed(e);
        // Only a press on this group's own header toggles it, not one on a child item.
        if (Items.Count > 0 && (e.Source as Visual)?.FindAncestorOfType<SideMenuItem>(true) == this)
        {
            IsExpanded = !IsExpanded;
            e.Handled = true;
        }
    }
}

/// <summary>Row of travelling dots shown while work is running.</summary>
public class LoadingCircle : Control
{
    private const int DotCount = 5;
    private readonly DispatcherTimer _timer = new() { Interval = TimeSpan.FromMilliseconds(33) };
    private double _angle;

    public static readonly StyledProperty<bool> IsRunningProperty =
        AvaloniaProperty.Register<LoadingCircle, bool>(nameof(IsRunning), true);

    public static readonly StyledProperty<double> DotSpeedProperty =
        AvaloniaProperty.Register<LoadingCircle, double>(nameof(DotSpeed), 4);

    public static readonly StyledProperty<double> DotDiameterProperty =
        AvaloniaProperty.Register<LoadingCircle, double>(nameof(DotDiameter), 6);

    public static readonly StyledProperty<IBrush?> ForegroundProperty =
        TextElement.ForegroundProperty.AddOwner<LoadingCircle>();

    public LoadingCircle() => _timer.Tick += (_, _) =>
    {
        if (!IsRunning || !IsEffectivelyVisible)
            return;
        _angle = (_angle + 360 * _timer.Interval.TotalSeconds / Math.Max(0.5, DotSpeed) * 2) % 360;
        InvalidateVisual();
    };

    public bool IsRunning { get => GetValue(IsRunningProperty); set => SetValue(IsRunningProperty, value); }
    public double DotSpeed { get => GetValue(DotSpeedProperty); set => SetValue(DotSpeedProperty, value); }
    public double DotDiameter { get => GetValue(DotDiameterProperty); set => SetValue(DotDiameterProperty, value); }
    public IBrush? Foreground { get => GetValue(ForegroundProperty); set => SetValue(ForegroundProperty, value); }

    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e)
    {
        base.OnAttachedToVisualTree(e);
        _timer.Start();
    }

    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e)
    {
        _timer.Stop();
        base.OnDetachedFromVisualTree(e);
    }

    public override void Render(DrawingContext context)
    {
        double radius = (Math.Min(Bounds.Width, Bounds.Height) - DotDiameter) / 2;
        for (int i = 0; i < DotCount && radius > 0; i++)
        {
            double a = (_angle - i * 24) * Math.PI / 180;
            var center = new Point(Bounds.Width / 2 + radius * Math.Sin(a), Bounds.Height / 2 - radius * Math.Cos(a));
            using (context.PushOpacity(1 - i * 0.17))
                context.DrawEllipse(Foreground ?? Brushes.MediumPurple, null, center, DotDiameter / 2, DotDiameter / 2);
        }
    }
}
