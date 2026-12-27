using System.Collections.ObjectModel;
using System.Collections.Specialized;

namespace WpfCompat;

/// <summary>One log line. Selectable, and carries its own margin and line height.</summary>
public class Paragraph : SelectableTextBlock
{
    public Paragraph()
    {
        TextWrapping = TextWrapping.Wrap;
        Inlines ??= new InlineCollection();
    }

    public Paragraph(Inline inline) : this() => Inlines!.Add(inline);

    protected override Type StyleKeyOverride => typeof(SelectableTextBlock);

    public TextPointer ContentStart => new(this);
    public TextPointer ContentEnd => new(this);
}

/// <summary>Clickable link inside a text block.</summary>
public class Hyperlink : InlineUIContainer
{
    private readonly TextBlock _label = new()
    {
        Foreground = Brushes.RoyalBlue,
        TextDecorations = Avalonia.Media.TextDecorations.Underline,
        Cursor = Cursors.Hand
    };

    public Hyperlink()
    {
        Child = _label;
        BaselineAlignment = BaselineAlignment.TextBottom;
        _label.PointerReleased += (_, _) =>
        {
            if (NavigateUri != null)
                RequestNavigate?.Invoke(this, new RequestNavigateEventArgs(NavigateUri));
        };
    }

    public event EventHandler<RequestNavigateEventArgs>? RequestNavigate;

    [Avalonia.Metadata.Content]
    public string Text { get => _label.Text ?? ""; set => _label.Text = value; }

    public Uri? NavigateUri { get; set; }

    public new IBrush? Foreground { get => _label.Foreground; set => _label.Foreground = value; }
}

public class BlockUIContainer : Border
{
    public BlockUIContainer(Control child) => Child = child;
}

public sealed class BlockCollection : ObservableCollection<Control>
{
    public Control? FirstBlock => Count > 0 ? this[0] : null;
    public Control? LastBlock => Count > 0 ? this[^1] : null;
    public new bool Remove(Control? block) => block != null && base.Remove(block);
}

public sealed class FlowDocument
{
    [Avalonia.Metadata.Content]
    public BlockCollection Blocks { get; } = new();
    public Thickness PagePadding { get; set; }
    public double ColumnWidth { get; set; }
    public double ColumnGap { get; set; }
    public TextAlignment TextAlignment { get; set; }
    public FontWeight FontWeight { get; set; } = FontWeight.Normal;
    public FontFamily? FontFamily { get; set; }
    public double FontSize { get; set; } = double.NaN;
    public double LineHeight { get; set; } = double.NaN;
    public IBrush? Foreground { get; set; }

    public FlowDocument() { }
    public FlowDocument(Control block) => Blocks.Add(block);

    public TextPointer ContentStart => new(this);
    public TextPointer ContentEnd => new(this);
}

public sealed record TextPointer(object Source);

/// <summary>Reads the plain text of a whole document or a single block.</summary>
public sealed class TextRange(TextPointer start, TextPointer end)
{
    private readonly TextPointer _end = end;

    public string Text => start.Source switch
    {
        FlowDocument doc => string.Concat(doc.Blocks.Select(b => PlainText(b) + Environment.NewLine)),
        Control block => PlainText(block),
        _ => ""
    };

    public static string PlainText(object? node) => node switch
    {
        TextBlock { Inlines.Count: > 0 } text => string.Concat(text.Inlines!.Select(PlainText)),
        TextBlock text => text.Text ?? "",
        Run run => run.Text ?? "",
        LineBreak => Environment.NewLine,
        Hyperlink link => link.Text,
        Span span => string.Concat(span.Inlines.Select(PlainText)),
        Panel panel => string.Join(panel is Grid ? " " : Environment.NewLine, panel.Children.Select(PlainText)),
        Decorator decorator => PlainText(decorator.Child),
        _ => ""
    };
}

/// <summary>Read-only rich text log view backed by a list of blocks.</summary>
public class RichTextBox : ContentControl
{
    private readonly StackPanel _panel = new();
    private readonly ScrollViewer _scroll;
    private FlowDocument _document = new();

    public static readonly StyledProperty<bool> IsReadOnlyProperty =
        AvaloniaProperty.Register<RichTextBox, bool>(nameof(IsReadOnly));

    public static readonly StyledProperty<ScrollBarVisibility> VerticalScrollBarVisibilityProperty =
        AvaloniaProperty.Register<RichTextBox, ScrollBarVisibility>(nameof(VerticalScrollBarVisibility), ScrollBarVisibility.Auto);

    public static readonly StyledProperty<ScrollBarVisibility> HorizontalScrollBarVisibilityProperty =
        AvaloniaProperty.Register<RichTextBox, ScrollBarVisibility>(nameof(HorizontalScrollBarVisibility), ScrollBarVisibility.Disabled);

    public RichTextBox()
    {
        HorizontalContentAlignment = HorizontalAlignment.Stretch;
        VerticalContentAlignment = VerticalAlignment.Stretch;
        _scroll = new ScrollViewer { Content = _panel, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled };
        Content = _scroll;
        var copyAll = new MenuItem { Header = "复制全部" };
        copyAll.Click += (_, _) => Clipboard.SetText(new TextRange(_document.ContentStart, _document.ContentEnd).Text);
        ContextMenu = new ContextMenu { Items = { copyAll } };
        Attach(_document);
    }

    protected override Type StyleKeyOverride => typeof(ContentControl);

    public bool IsReadOnly { get => GetValue(IsReadOnlyProperty); set => SetValue(IsReadOnlyProperty, value); }

    public ScrollBarVisibility VerticalScrollBarVisibility
    {
        get => GetValue(VerticalScrollBarVisibilityProperty);
        set => SetValue(VerticalScrollBarVisibilityProperty, value);
    }

    public ScrollBarVisibility HorizontalScrollBarVisibility
    {
        get => GetValue(HorizontalScrollBarVisibilityProperty);
        set => SetValue(HorizontalScrollBarVisibilityProperty, value);
    }

    public FlowDocument Document
    {
        get => _document;
        set
        {
            _document.Blocks.CollectionChanged -= OnBlocksChanged;
            _document = value ?? new FlowDocument();
            Attach(_document);
        }
    }

    public double VerticalOffset => _scroll.Offset.Y;

    public void ScrollToEnd() => Dispatcher.UIThread.Post(_scroll.ScrollToEnd, DispatcherPriority.Background);

    public void ScrollToHome() => _scroll.ScrollToHome();

    public void AppendText(string text)
    {
        if (_document.Blocks.LastBlock is not Paragraph last)
            _document.Blocks.Add(last = new Paragraph());
        last.Inlines!.Add(new Run(text));
    }

    private void Attach(FlowDocument document)
    {
        document.Blocks.CollectionChanged += OnBlocksChanged;
        _panel.Children.Clear();
        _panel.Children.AddRange(document.Blocks);
        if (!double.IsNaN(document.FontSize))
            FontSize = document.FontSize;
        if (document.Foreground != null)
            Foreground = document.Foreground;
    }

    private void OnBlocksChanged(object? sender, NotifyCollectionChangedEventArgs e)
    {
        if (e.Action == NotifyCollectionChangedAction.Reset)
        {
            _panel.Children.Clear();
            return;
        }
        if (e.OldItems != null)
            _panel.Children.RemoveAll(e.OldItems.Cast<Control>());
        if (e.NewItems != null)
            _panel.Children.InsertRange(e.NewStartingIndex, e.NewItems.Cast<Control>());
    }
}
