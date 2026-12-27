#!/usr/bin/env python3
"""Rewrite this project's WPF C# to Avalonia plus the WpfCompat layer, in place.

Usage: port_cs.py <file.cs> [...]

Purely textual; anything it cannot express is left for the compiler to flag.
"""
import re
import sys

COMPAT = {
    "MessageBox", "MessageBoxButton", "MessageBoxImage", "MessageBoxResult", "RichTextBox", "GroupBox",
    "ColorConverter", "Cursors", "Clipboard", "DataFormats", "CollectionViewSource", "Paragraph",
    "FlowDocument", "FolderBrowserDialog", "DialogResult", "BitmapImage", "BitmapCacheOption",
    "Window", "TextRange", "SystemParameters", "BlockUIContainer", "RequestNavigateEventArgs",
}
SPECIAL = {
    "Orientation": "Avalonia.Layout.Orientation", "HorizontalAlignment": "Avalonia.Layout.HorizontalAlignment",
    "VerticalAlignment": "Avalonia.Layout.VerticalAlignment", "Thickness": "Avalonia.Thickness",
    "Point": "Avalonia.Point", "Size": "Avalonia.Size", "Brush": "Avalonia.Media.IBrush",
    "MouseButtonEventArgs": "Avalonia.Input.PointerEventArgs", "MouseEventArgs": "Avalonia.Input.PointerEventArgs",
    "TextCompositionEventArgs": "Avalonia.Input.TextInputEventArgs",
    "DragEventArgs": "Avalonia.Input.DragEventArgs", "DragDropEffects": "Avalonia.Input.DragDropEffects",
    "FontWeights": "Avalonia.Media.FontWeight", "DragDeltaEventArgs": "Avalonia.Input.VectorEventArgs",
    "ButtonBase": "Avalonia.Controls.Button", "Application": "WpfCompat.AppHost",
}
NAMESPACES = {
    "Controls.Primitives": "Avalonia.Controls.Primitives", "Controls": "Avalonia.Controls",
    "Documents": "Avalonia.Controls.Documents", "Media.Effects": "Avalonia.Media",
    "Media.Imaging": "Avalonia.Media.Imaging", "Media": "Avalonia.Media", "Input": "Avalonia.Input",
    "Threading": "Avalonia.Threading", "Data": "Avalonia.Data", "Shapes": "Avalonia.Controls.Shapes",
    "Interop": "WpfCompat", "Forms": "WpfCompat", "Navigation": "WpfCompat", "": "Avalonia",
}
FQ = re.compile(r"(?<![\w.])System\.Windows\.((?:(?:Controls|Primitives|Documents|Media|Effects|Imaging|Input"
                r"|Threading|Data|Shapes|Interop|Forms|Navigation|Automation|Animation|Markup)\.)*)(\w+)")

# (pattern, replacement) applied in order to code outside `using` lines.
RULES = [
    (r"(?<![\w.])Microsoft\.Win32\.(OpenFileDialog|SaveFileDialog)", r"WpfCompat.\1"),
    (r"\bVisibility\.Visible\b", "true"),
    (r"\bVisibility\.(Collapsed|Hidden)\b", "false"),
    (r"\.Visibility\b", ".IsVisible"),
    (r"(?m)^(\s*)Visibility = ", r"\1IsVisible = "),
    (r"([{,]\s*)Visibility = ", r"\1IsVisible = "),
    (r"\bVisibility(\??) (\w+)", r"bool\1 \2"),
    (r"\bApplication\.Current\??\.Dispatcher\??\.", "UiDispatcher.Current."),
    (r"\bWpfCompat\.AppHost\.Current\??\.Dispatcher\??\.", "UiDispatcher.Current."),
    (r"(?<![\w.])(?:this\.)?Dispatcher\??\.(?=(?:Invoke|BeginInvoke|InvokeAsync|CheckAccess|HasShutdown)\w*)",
     "UiDispatcher.Current."),
    (r"\b\w+\.Dispatcher\.(?=(?:Invoke|BeginInvoke|InvokeAsync|CheckAccess|HasShutdown)\w*)", "UiDispatcher.Current."),
    (r"\bFontWeights\.", "FontWeight."),
    (r"\bFontStyles\.", "FontStyle."),
    (r"\.ActualWidth\b", ".Bounds.Width"), (r"\.ActualHeight\b", ".Bounds.Height"),
    (r"(?<![\w.])ActualWidth\b", "Bounds.Width"), (r"(?<![\w.])ActualHeight\b", "Bounds.Height"),
    (r"(\b[\w.]+)\.ToolTip = ([^;]+);", r"ToolTip.SetTip(\1, \2);"),
    (r"(?m)^(\s*)ToolTip = ", r"\1[ToolTip.TipProperty] = "),
    (r"\.Style = ", ".Theme = "), (r"(?m)^(\s*)Style = ", r"\1Theme = "),
    (r"\bas Style\b", "as ControlTheme"), (r"\(Style\)", "(ControlTheme)"),
    (r"\bPreviewMouseLeftButtonUp \+=", "PointerReleased +="), (r"\bMouseLeftButtonUp \+=", "PointerReleased +="),
    (r"\bPreviewMouseLeftButtonDown \+=", "PointerPressed +="), (r"\bMouseLeftButtonDown \+=", "PointerPressed +="),
    (r"\bMouseEnter \+=", "PointerEntered +="), (r"\bMouseLeave \+=", "PointerExited +="),
    (r"\bPreviewMouseMove \+=", "PointerMoved +="), (r"\bMouseMove \+=", "PointerMoved +="),
    (r"\bMouse(?:Button)?EventArgs\b", "PointerEventArgs"), (r"\bMouseWheelEventArgs\b", "PointerWheelEventArgs"),
    (r"\bTextCompositionEventArgs\b", "TextInputEventArgs"), (r"\bContextMenuEventArgs\b", "ContextRequestedEventArgs"),
    (r"\be\.Effects\b", "e.DragEffects"), (r"\be\.OriginalSource\b", "e.Source"),
    (r"\b(FrameworkElement|UIElement)\b", "Control"), (r"\bDependencyObject\b", "AvaloniaObject"),
    (r"\bBinding\.DoNothing\b", "BindingOperations.DoNothing"), (r"\bImageSource\b", "IImage"),
    (r"(?<=[\s(<,])Brush(?=\??[\s>)]\s*\w*)", "IBrush"), (r"\bas SolidColorBrush\b", "as ISolidColorBrush"),
    (r"\bis SolidColorBrush\b", "is ISolidColorBrush"),
    (r"\bnew Window\b", "new WpfWindow"), (r"(?<=: )Window\b", "WpfWindow"), (r"\bWpfCompat\.Window\b", "WpfCompat.WpfWindow"),
    (r"\bHandyControl\.(Controls|Data)\.", "WpfCompat."),
    (r"\bBlock (\w+)(?= in | =|;|\))", r"Control \1"),
    (r"\bIsKeyboardFocusWithin\b", "IsKeyboardFocusWithin"),
]
RULES = [(re.compile(p), r) for p, r in RULES]


def resolve(m):
    space, name = m.group(1).rstrip("."), m.group(2)
    if name in COMPAT:
        return "WpfCompat." + name
    if name in SPECIAL:
        return SPECIAL[name]
    return f"{NAMESPACES.get(space, 'Avalonia')}.{name}"


def convert(text):
    # Encoding.UTF8 BOMs and line endings are preserved by the caller.
    text = re.sub(r"(?m)^[ \t]*using (System\.Windows(\.\w+)*|SharpVectors[\w.]*|HandyControl[\w.]*|Microsoft\.Win32);[ \t]*\r?\n",
                  "", text)
    text = FQ.sub(resolve, text)
    for pattern, repl in RULES:
        text = pattern.sub(repl, text)
    return text


def main(paths):
    for path in paths:
        with open(path, encoding="utf-8-sig", newline="") as f:
            source = f.read()
        result = convert(source)
        if result != source:
            with open(path, "w", encoding="utf-8", newline="") as f:
                f.write(result)
            print("ported", path)


if __name__ == "__main__":
    main(sys.argv[1:])
