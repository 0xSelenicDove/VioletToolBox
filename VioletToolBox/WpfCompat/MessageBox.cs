namespace WpfCompat;

public enum MessageBoxButton { OK, OKCancel, YesNoCancel, YesNo }

public enum MessageBoxImage { None, Error, Question, Warning, Information, Asterisk = Information, Hand = Error, Exclamation = Warning, Stop = Error }

public enum MessageBoxResult { None, OK, Cancel, Yes, No }

/// <summary>Modal message box; Mac button order puts the confirming action on the right.</summary>
public static class MessageBox
{
    public static MessageBoxResult Show(string text, string caption = "", MessageBoxButton button = MessageBoxButton.OK,
        MessageBoxImage icon = MessageBoxImage.None, MessageBoxResult defaultResult = MessageBoxResult.None) =>
        Show(null, text, caption, button, icon, defaultResult);

    public static MessageBoxResult Show(Window? owner, string text, string caption = "",
        MessageBoxButton button = MessageBoxButton.OK, MessageBoxImage icon = MessageBoxImage.None,
        MessageBoxResult defaultResult = MessageBoxResult.None) =>
        Dispatcher.UIThread.CheckAccess()
            ? ShowCore(owner, text, caption, button, icon, defaultResult)
            : Dispatcher.UIThread.Invoke(() => ShowCore(owner, text, caption, button, icon, defaultResult));

    private static MessageBoxResult ShowCore(Window? owner, string text, string caption, MessageBoxButton button,
        MessageBoxImage icon, MessageBoxResult defaultResult)
    {
        (string Label, MessageBoxResult Result)[] choices = button switch
        {
            MessageBoxButton.OKCancel => [("取消", MessageBoxResult.Cancel), ("确定", MessageBoxResult.OK)],
            MessageBoxButton.YesNo => [("否", MessageBoxResult.No), ("是", MessageBoxResult.Yes)],
            MessageBoxButton.YesNoCancel =>
                [("取消", MessageBoxResult.Cancel), ("否", MessageBoxResult.No), ("是", MessageBoxResult.Yes)],
            _ => [("确定", MessageBoxResult.OK)]
        };
        // Closing the window counts as the safest answer on offer, never as consent.
        MessageBoxResult result = button == MessageBoxButton.OK ? MessageBoxResult.OK : choices[0].Result;
        MessageBoxResult preferred = defaultResult == MessageBoxResult.None ? choices[^1].Result : defaultResult;

        var window = new WpfWindow
        {
            Title = string.IsNullOrWhiteSpace(caption) ? "紫罗兰工具箱" : caption,
            SizeToContent = SizeToContent.WidthAndHeight,
            CanResize = false,
            MinWidth = 320,
            MaxWidth = 560,
            ShowInTaskbar = false,
            WindowStartupLocation = WindowStartupLocation.CenterOwner,
            Owner = owner
        };

        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 10,
            HorizontalAlignment = HorizontalAlignment.Right
        };
        foreach ((string label, MessageBoxResult value) in choices)
        {
            bool isDefault = value == preferred;
            var item = new Button
            {
                Content = Localize(label),
                MinWidth = 80,
                Height = 32,
                IsDefault = isDefault,
                IsCancel = value is MessageBoxResult.Cancel || (value == MessageBoxResult.No && button == MessageBoxButton.YesNo),
                Background = isDefault ? SolidColorBrush.Parse("#8B5CF6") : SolidColorBrush.Parse("#F1F3F5"),
                Foreground = isDefault ? Brushes.White : SolidColorBrush.Parse("#2F3A45")
            };
            item.Click += (_, _) =>
            {
                result = value;
                window.Close();
            };
            buttons.Children.Add(item);
        }

        (string glyph, string color) = icon switch
        {
            MessageBoxImage.Error => ("✕", "#DC2626"),
            MessageBoxImage.Warning => ("!", "#D97706"),
            MessageBoxImage.Question => ("?", "#2563EB"),
            MessageBoxImage.Information => ("i", "#2563EB"),
            _ => ("", "#000000")
        };
        var body = new DockPanel { Margin = new Thickness(0, 0, 0, 18) };
        if (glyph.Length > 0)
        {
            var badge = new Border
            {
                Width = 32, Height = 32, CornerRadius = new CornerRadius(16), Margin = new Thickness(0, 0, 14, 0),
                Background = SolidColorBrush.Parse(color), VerticalAlignment = VerticalAlignment.Top,
                Child = new TextBlock
                {
                    Text = glyph, Foreground = Brushes.White, FontSize = 17, FontWeight = FontWeight.Bold,
                    HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center
                }
            };
            DockPanel.SetDock(badge, Dock.Left);
            body.Children.Add(badge);
        }
        body.Children.Add(new ScrollViewer
        {
            MaxHeight = 420,
            Content = new SelectableTextBlock { Text = text, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center }
        });
        window.Content = new StackPanel { Margin = new Thickness(22), Children = { body, buttons } };
        window.ShowDialog();
        return result;
    }

    /// <summary>Lets the app translate button labels; identity until the main window installs its translator.</summary>
    public static Func<string, string> Localize { get; set; } = text => text;
}
