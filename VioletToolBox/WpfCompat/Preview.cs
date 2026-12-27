using System.Reflection;
using Avalonia.LogicalTree;

namespace WpfCompat;

/// <summary>
/// WPF Preview* mouse events. Avalonia controls such as buttons mark pointer events as handled before
/// ordinary handlers run, so these are attached to the tunnelling phase. The value is the name of a
/// handler method on the containing window.
/// </summary>
public static class Preview
{
    public static readonly AttachedProperty<string?> PressedProperty = Register("Pressed", InputElement.PointerPressedEvent);
    public static readonly AttachedProperty<string?> MovedProperty = Register("Moved", InputElement.PointerMovedEvent);
    public static readonly AttachedProperty<string?> ReleasedProperty = Register("Released", InputElement.PointerReleasedEvent);

    public static string? GetPressed(Control c) => c.GetValue(PressedProperty);
    public static void SetPressed(Control c, string? value) => c.SetValue(PressedProperty, value);
    public static string? GetMoved(Control c) => c.GetValue(MovedProperty);
    public static void SetMoved(Control c, string? value) => c.SetValue(MovedProperty, value);
    public static string? GetReleased(Control c) => c.GetValue(ReleasedProperty);
    public static void SetReleased(Control c, string? value) => c.SetValue(ReleasedProperty, value);

    private static AttachedProperty<string?> Register(string name, RoutedEvent routedEvent)
    {
        var property = AvaloniaProperty.RegisterAttached<Control, string?>(name, typeof(Preview));
        property.Changed.AddClassHandler<Control>((control, change) =>
        {
            if (change.GetNewValue<string?>() is not { Length: > 0 } method)
                return;
            Action<object, PointerEventArgs>? handler = null;
            control.AddHandler(routedEvent, new EventHandler<RoutedEventArgs>((sender, e) =>
            {
                handler ??= Resolve(control, method);
                handler(sender!, (PointerEventArgs)e);
            }), RoutingStrategies.Tunnel);
        });
        return property;
    }

    private static Action<object, PointerEventArgs> Resolve(Control control, string method)
    {
        Window owner = control.FindLogicalAncestorOfType<Window>() ?? TopLevel.GetTopLevel(control) as Window
            ?? throw new InvalidOperationException($"{method}: 控件不在窗口中");
        MethodInfo info = owner.GetType().GetMethod(method, BindingFlags.Instance | BindingFlags.NonPublic | BindingFlags.Public)
            ?? throw new MissingMethodException(owner.GetType().Name, method);
        return info.CreateDelegate<Action<object, PointerEventArgs>>(owner);
    }
}
