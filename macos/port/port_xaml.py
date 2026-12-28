#!/usr/bin/env python3
"""Convert this project's WPF XAML into Avalonia AXAML.

Usage: port_xaml.py <in.xaml> <out.axaml>

Only covers the WPF features VioletToolBox uses. Style -> ControlTheme, triggers ->
nested selectors, data triggers -> bound style classes. Storyboards are dropped.
Anything the converter does not understand is reported on stderr.
"""
import re
import sys
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape, quoteattr

WPF = "http://schemas.microsoft.com/winfx/2006/xaml/presentation"
X = "http://schemas.microsoft.com/winfx/2006/xaml"
PREFIX = {
    WPF: "", X: "x",
    "https://handyorg.github.io/handycontrol": "c",
    "http://sharpvectors.codeplex.com/svgc/": "c",
    "clr-namespace:WpfApp1": "local",
    "clr-namespace:test1": "test1",
}
KEY = "x:Key"
NAME = "x:Name"

DROP_ATTRS = {
    "SnapsToDevicePixels", "TextOptions.TextFormattingMode", "TextOptions.TextRenderingMode",
    "RenderOptions.BitmapScalingMode", "FocusVisualStyle", "Language", "AllowsTransparency",
    "RecognizesAccessKey", "IsDocumentEnabled", "PagePadding", "ColumnWidth", "ColumnGap",
    "CanUserAddRows", "CanUserDeleteRows", "AlternationCount", "SelectionUnit", "PanningMode",
    "ScrollViewer.PanningMode", "KeyboardNavigation.DirectionalNavigation", "IsItemsHost",
    "IsSynchronizedWithCurrentItem", "StaysOpenOnEdit", "PopupAnimation", "ElementStyle",
    "EditingElementStyle", "CacheMode", "mc:Ignorable", "ToolTipService.ShowDuration",
    "ToolTipService.InitialShowDelay", "ToolTipService.ShowOnDisabled", "FontFamily",
    "TextElement.FontFamily", "StrokeDashCap", "HeaderStyle", "ContentTemplateSelector",
    "AlternatingRowBackground", "IsThreeState_", "Validation.ErrorTemplate", "RenderingBias",
    "ClickMode", "IsTextSearchEnabled", "PreviewMouseWheel", "PreviewTextInput",
}
RENAME = {
    "Style": "Theme", "ToolTip": "ToolTip.Tip", "Panel.ZIndex": "ZIndex",
    "ItemContainerStyle": "ItemContainerTheme", "RowStyle": "RowTheme", "CellStyle": "CellTheme",
    "ColumnHeaderStyle": "ColumnHeaderTheme",
    "PreviewMouseLeftButtonUp": "c:Preview.Released", "MouseLeftButtonUp": "PointerReleased",
    "PreviewMouseLeftButtonDown": "c:Preview.Pressed", "MouseLeftButtonDown": "PointerPressed",
    "PreviewMouseMove": "c:Preview.Moved",
    "MouseDoubleClick": "DoubleTapped", "ContextMenuOpening": "ContextRequested",
    "GotKeyboardFocus": "GotFocus", "LostKeyboardFocus": "LostFocus",
    "AllowDrop": "DragDrop.AllowDrop",
    "Drop": "DragDrop.Drop", "DragOver": "DragDrop.DragOver", "DragEnter": "DragDrop.DragEnter",
    "PreviewDragOver": "DragDrop.DragOver", "DisplayMemberPath": "DisplayMemberBinding",
    "RadiusX": "RadiusX", "TextSearch.TextPath": "TextSearch.TextBinding",
}
SCROLL = {"VerticalScrollBarVisibility", "HorizontalScrollBarVisibility"}
PSEUDO = {
    ("IsMouseOver", "True"): ":pointerover", ("IsMouseOver", "False"): ":not(:pointerover)",
    ("IsHighlighted", "True"): ":pointerover", ("IsEnabled", "False"): ":disabled",
    ("IsEnabled", "True"): ":not(:disabled)", ("IsPressed", "True"): ":pressed",
    ("IsSelected", "True"): ":selected", ("IsSelected", "False"): ":not(:selected)",
    ("IsChecked", "True"): ":checked", ("IsChecked", "False"): ":unchecked",
    ("IsKeyboardFocused", "True"): ":focus", ("IsFocused", "True"): ":focus",
    ("IsKeyboardFocusWithin", "True"): ":focus-within",
    ("AlternationIndex", "1"): ":nth-child(even)",
    ("ItemsControl.AlternationIndex", "1"): ":nth-child(even)",
}
# Controls whose WPF style falls back to the system template when it sets none.
TEMPLATED = {
    "Button", "ToggleButton", "CheckBox", "RadioButton", "TextBox", "ComboBox", "ComboBoxItem",
    "ListBox", "ListBoxItem", "ProgressBar", "Label", "DataGridCell", "DataGridRow",
    "DataGridColumnHeader", "c:GroupBox", "Slider", "c:SvgViewbox", "ScrollBar",
}
CUSTOM = {"GroupBox", "RichTextBox", "FlowDocument", "Paragraph", "Hyperlink"}


GENERATED = {"DataGridRow", "DataGridCell", "ListBoxItem", "ComboBoxItem"}
FLAG_LIMIT = 40


def warn(msg):
    print("WARN", msg, file=sys.stderr)


class Node:
    __slots__ = ("tag", "attrs", "kids", "text")

    def __init__(self, tag, attrs=None, kids=None, text=None):
        self.tag, self.attrs, self.kids, self.text = tag, dict(attrs or {}), list(kids or []), text

    def walk(self):
        yield self
        for k in self.kids:
            yield from k.walk()


def qname(name):
    m = re.match(r"\{(.*)\}(.*)", name)
    if not m:
        return name
    ns, local = m.groups()
    prefix = PREFIX.get(ns, "mc" if "compatibility" in ns else "d")
    head = local.split(".")[0]
    if prefix == "" and head in CUSTOM:
        prefix = "c"
    return f"{prefix}:{local}" if prefix else local


def load(e):
    kids = []
    if e.text and e.text.strip():
        kids.append(Node("#text", text=e.text.strip()))
    for c in e:
        kids.append(load(c))
        if c.tail and c.tail.strip():
            kids.append(Node("#text", text=c.tail.strip()))
    attrs = {qname(k): v for k, v in e.attrib.items()}
    if "Name" in attrs:
        attrs[NAME] = attrs.pop("Name")
    return Node(qname(e.tag), attrs, kids)


def type_name(v):
    v = v.strip()
    m = re.match(r"\{x:Type\s+(?:TypeName=)?([\w:]+)\}", v)
    v = m.group(1) if m else v
    v = v.replace("svg:", "c:").replace("hc:", "c:")
    return "c:" + v if v in CUSTOM else v


def selector_type(t):
    return t.replace(":", "|")


def fix_value(prop, v):
    """Translate one attribute value."""
    short = prop.split(".")[-1]
    if v.startswith("{"):
        v = v.replace("svg:", "c:").replace("hc:", "c:")
        v = re.sub(r"\{x:Type (" + "|".join(CUSTOM) + r")\}", r"{x:Type c:\1}", v)
        v = re.sub(r"RelativeSource\s+AncestorType=\{x:Type ([\w:]+)\}", r"RelativeSource AncestorType=\1", v)
        v = re.sub(r"RelativeSource\s+AncestorType=", "RelativeSource FindAncestor, AncestorType=", v)
        v = re.sub(r"UpdateSourceTrigger=LostFocus", "UpdateSourceTrigger=LostFocus", v)
        v = re.sub(r",\s*(NotifyOn\w+|ValidatesOn\w+)=\w+", "", v)
        return v
    if short in ("StartPoint", "EndPoint", "RenderTransformOrigin"):
        return ",".join(f"{float(p) * 100:g}%" for p in re.split(r"[ ,]+", v.strip()))
    if short == "Cursor":
        return {"IBeam": "Ibeam", "SizeAll": "SizeAll"}.get(v, v)
    if short in ("Source", "ImageSource"):
        v = re.sub(r"^pack://application:,,,/(VioletToolBox;component/)?", "", v).lstrip("/")
        return "avares://VioletToolBox/" + v if re.search(r"\.(png|jpe?g|ico|svg)$", v, re.I) else v
    if short in ("TextTrimming",):
        return v
    if short in ("StrokeDashArray",):
        return re.sub(r"\s+", ",", v.strip())
    return v


def fix_attr(tag, k, v):
    """Return (name, value) or None when the attribute has no Avalonia counterpart."""
    base = k.split(":")[-1]
    if k in DROP_ATTRS or k.startswith(("d:", "mc:")) or (base == "Cursor" and v == ""):
        return None
    if k in ("Width", "Height") and v == "Auto" and tag not in ("ColumnDefinition", "RowDefinition") \
            and not tag.startswith("DataGrid"):
        return None
    if k == "UIElement.IsMouseOver":
        k = "IsMouseOver"
    k = re.sub(r"^(FrameworkElement|UIElement|Control|TextBlock)\.(?=[A-Z])", "", k)
    if k == "Visibility":
        if v.startswith("{"):
            v = re.sub(r",\s*Converter=\{StaticResource Bool(ean)?ToVisibility\w*\}", "", v)
            return "IsVisible", fix_value(k, v)
        return "IsVisible", "True" if v == "Visible" else "False"
    if k == "DisplayMemberPath":
        return "DisplayMemberBinding", "{Binding %s}" % v
    if k == "TextSearch.TextPath":
        return "TextSearch.TextBinding", "{Binding %s}" % v
    if k in SCROLL and tag in ("TextBox", "ListBox", "ComboBox", "Button"):
        return "ScrollViewer." + k, v
    if k == "ImageSource":
        return "Source", fix_value(k, v)
    if tag == "Popup":
        if k == "StaysOpen":
            return "IsLightDismissEnabled", "False" if v == "True" else "True"
    if tag == "Popup" and k == "Placement" and v == "MousePoint":
        return k, "Pointer"
    if k == "IsReadOnly" and tag == "ComboBox":
        return None
    if k == "TextDecorations" and v == "None":
        return k, "{x:Null}"
    return RENAME.get(k, k), fix_value(k, v)


class Converter:
    def __init__(self, root):
        self.root = root
        self.class_count = 0
        self.keyed_classes = {}   # style key -> [(class, binding expression)]
        self.based_on = {}        # style key -> parent key
        self.flag_count = 0       # attached flags handed out to generated containers

    # ---- styles -----------------------------------------------------------
    def binding_class(self, binding, value, holder):
        self.class_count += 1
        name = f"dt{self.class_count}"
        if value == "{x:Null}":
            value = "{x:Null}"
        body = fix_value("Binding", binding).rstrip()[:-1].rstrip()
        param = "" if value in ("", None) else value
        expr = "%s, Converter={x:Static c:TriggerMatch.Instance}, ConverterParameter=%s}" % (
            body, "''" if param == "" else (param if param.startswith("{") else f"'{param}'"))
        holder.append((name, expr))
        return "." + name

    def condition(self, node, holder):
        prop, value = node.attrs.get("Property"), node.attrs.get("Value", "")
        if node.tag == "DataTrigger" or "Binding" in node.attrs:
            return self.binding_class(node.attrs["Binding"], value, holder)
        prop = re.sub(r"^(UIElement|FrameworkElement|Control|ButtonBase|ListBoxItem)\.", "", prop)
        hit = PSEUDO.get((prop, value))
        return hit if hit else f"[{prop}={value}]"

    def setter(self, node, owner=None):
        prop = node.attrs["Property"]
        if node.kids:
            fixed = fix_attr("", prop, "x")
            if fixed is None:
                return None
            kids = [k for v in node.kids for k in v.kids]
            return Node("Setter", {"Property": fixed[0]}, [self.element(k) for k in kids])
        fixed = fix_attr("", prop, node.attrs.get("Value", ""))
        if fixed is None:
            return None
        name, value = fixed
        if name in ("Theme",) or (owner == "ListBox" and name == "HorizontalContentAlignment"):
            return None
        return Node("Setter", {"Property": name, "Value": value})

    def trigger_styles(self, triggers, names, holder):
        out = []
        for t in triggers:
            if t.tag == "#text":
                continue
            if t.tag not in ("Trigger", "DataTrigger", "MultiTrigger", "MultiDataTrigger"):
                warn(f"trigger {t.tag} skipped")
                continue
            if t.tag.startswith("Multi"):
                conds = [c for k in t.kids if k.tag.endswith(".Conditions") for c in k.kids]
            else:
                conds = [t]
            parts = [self.condition(c, holder) for c in conds]
            classes = "".join(sorted(parts, key=lambda p: (p[0] != ".", p)))
            groups = {}
            for s in t.kids:
                if s.tag.endswith(".Setters"):
                    setters = s.kids
                elif s.tag == "Setter":
                    setters = [s]
                else:
                    continue
                for one in setters:
                    target = one.attrs.get("TargetName")
                    conv = self.setter(one)
                    if conv is not None:
                        groups.setdefault(target, []).append(conv)
            for target, setters in groups.items():
                sel = "^" + classes
                if target:
                    if target not in names:
                        warn(f"trigger target {target} not found")
                        continue
                    sel += f" /template/ {selector_type(names[target])}#{target}"
                out.append(Node("Style", {"Selector": sel}, setters))
        return out

    def template(self, node):
        """Return (converted ControlTemplate, triggers, part names)."""
        names = {n.attrs[NAME]: n.tag for n in node.walk() if NAME in n.attrs}
        triggers = [t for k in node.kids if k.tag == "ControlTemplate.Triggers" for t in k.kids]
        body = [k for k in node.kids if k.tag not in ("ControlTemplate.Triggers", "ControlTemplate.Resources")]
        out = Node("ControlTemplate", {}, [self.element(k) for k in body])
        if "TargetType" in node.attrs:
            out.attrs["TargetType"] = type_name(node.attrs["TargetType"])
        target = out.attrs.get("TargetType", "")
        self.fix_parts(out, target)
        for p in out.walk():
            if p.tag != "ContentPresenter":
                continue
            source = p.attrs.pop("ContentSource", "Content")
            has_content = "Content" in p.attrs or any(k.tag.endswith(".Content") for k in p.kids)
            if not has_content:
                p.attrs["Content"] = "{TemplateBinding %s}" % ("SelectionBoxItem" if target == "ComboBox" else source)
                if target != "ComboBox":
                    p.attrs.setdefault("ContentTemplate", "{TemplateBinding %sTemplate}" % source)
        return out, triggers, names

    @staticmethod
    def fix_parts(template, target):
        """Give templates the named parts Avalonia's controls look up."""
        for n in list(template.walk()):
            if target == "ComboBox":
                if n.tag == "Popup":
                    n.attrs[NAME] = "PART_Popup"
                    n.attrs["IsOpen"] = "{TemplateBinding IsDropDownOpen, Mode=TwoWay}"
                    n.attrs["IsLightDismissEnabled"] = "True"
                elif n.tag == "ToggleButton":
                    n.attrs["IsHitTestVisible"] = "False"  # the ComboBox itself handles the press
                elif n.tag == "StackPanel" and not n.kids:
                    n.tag, n.attrs = "ItemsPresenter", {NAME: "PART_ItemsPresenter"}
            if target == "TextBox" and n.attrs.get(NAME) == "PART_ContentHost":
                n.attrs = {NAME: "PART_ScrollViewer", **{k: v for k, v in n.attrs.items() if k != NAME}}
                n.attrs["VerticalAlignment"] = "{TemplateBinding VerticalContentAlignment}"
                n.attrs["VerticalScrollBarVisibility"] = "{TemplateBinding (ScrollViewer.VerticalScrollBarVisibility)}"
                n.attrs["HorizontalScrollBarVisibility"] = "{TemplateBinding (ScrollViewer.HorizontalScrollBarVisibility)}"
                bind = ("CaretIndex", "SelectionStart", "SelectionEnd", "TextAlignment", "TextWrapping",
                        "LineHeight", "PasswordChar", "SelectionBrush", "SelectionForegroundBrush", "CaretBrush")
                n.kids = [Node("Panel", {}, [
                    Node("TextBlock", {"Text": "{TemplateBinding Watermark}", "Opacity": "0.5",
                                       "IsVisible": "{TemplateBinding Text, Converter={x:Static StringConverters.IsNullOrEmpty}}"}),
                    Node("TextPresenter", {NAME: "PART_TextPresenter", "Text": "{TemplateBinding Text, Mode=TwoWay}",
                                           **{b: "{TemplateBinding %s}" % b for b in bind}})])]
            for k, v in n.attrs.items():
                if v == "{TemplateBinding ActualWidth}":
                    n.attrs[k] = "{Binding Bounds.Width, RelativeSource={RelativeSource TemplatedParent}}"

    def style(self, node, in_resources):
        """Convert a Style; returns (ControlTheme, [(class, binding)])."""
        t = type_name(node.attrs.get("TargetType", "Control"))
        holder, setters, nested, names, trigger_nodes = [], [], [], {}, []
        has_template = False
        for k in node.kids:
            entries = k.kids if k.tag == "Style.Setters" else [k]
            for s in entries:
                if s.tag == "Setter":
                    tpl = next((g for v in s.kids for g in v.kids if g.tag == "ControlTemplate"), None)
                    if tpl is not None:
                        has_template = True
                        conv, trig, names = self.template(tpl)
                        conv.attrs.setdefault("TargetType", t)
                        setters.append(Node("Setter", {"Property": "Template"}, [conv]))
                        trigger_nodes.append((trig, names))
                    else:
                        c = self.setter(s, t)
                        if c is not None:
                            setters.append(c)
                elif s.tag == "Style.Triggers":
                    trigger_nodes.append((s.kids, {}))
                elif s.tag not in ("#text", "Style.Resources"):
                    warn(f"style child {s.tag} skipped")
        for trig, nm in trigger_nodes:
            nested += self.trigger_styles(trig, nm, holder)
            if t == "ToggleButton" and nm.get("PART_Ellipse") == "Ellipse":  # was a storyboard
                nested.append(Node("Style", {"Selector": "^:checked /template/ Ellipse#PART_Ellipse"},
                                   [Node("Setter", {"Property": "HorizontalAlignment", "Value": "Right"})]))
        if t in GENERATED and holder:
            setters += self.use_flags(holder, nested)
            holder = []
        attrs = {}
        if in_resources:
            attrs[KEY] = node.attrs.get(KEY) or "{x:Type %s}" % t
        attrs["TargetType"] = t
        base = node.attrs.get("BasedOn")
        implicit_self = in_resources and KEY not in node.attrs
        if base and not (implicit_self and "x:Type" in base):
            attrs["BasedOn"] = fix_value("BasedOn", base)
        elif (not has_template or base) and t in TEMPLATED:
            attrs["BasedOn"] = "{StaticResource Base%s}" % t.split(":")[-1]
        if "BasedOn" in attrs:
            m = re.match(r"\{StaticResource \{x:Type ([\w:]+)\}\}", attrs["BasedOn"])
            if m:
                if m.group(1) in TEMPLATED:
                    attrs["BasedOn"] = "{StaticResource Base%s}" % m.group(1).split(":")[-1]
                else:
                    del attrs["BasedOn"]
        return Node("ControlTheme", attrs, setters + nested), holder

    def use_flags(self, holder, nested):
        """Rows and cells are created by their list, so no element exists to carry class bindings.
        Bind attached flags from the theme instead and select on those."""
        setters = []
        for name, expr in holder:
            self.flag_count += 1
            if self.flag_count > FLAG_LIMIT:
                raise SystemExit("add more flags to TriggerFlags")
            flag = f"F{self.flag_count}"
            setters.append(Node("Setter", {"Property": f"c:TriggerFlags.{flag}", "Value": expr}))
            for style in nested:
                style.attrs["Selector"] = re.sub(
                    rf"\.{name}(?!\d)", f"[(c|TriggerFlags.{flag})=True]", style.attrs["Selector"])
        for style in nested:  # Avalonia parses only one [..] per compound, so nest the rest
            first, *rest = re.findall(r"\[\(c\|TriggerFlags\.F\d+\)=True\]", style.attrs["Selector"]) or [None]
            for cond in rest:
                style.attrs["Selector"] = style.attrs["Selector"].replace(cond, "")
                outer = style.attrs["Selector"]
                inner = Node("Style", {"Selector": "^" + cond}, style.kids)
                style.kids = [inner]
                style.attrs["Selector"] = outer
        return setters

    # ---- elements ---------------------------------------------------------
    def element(self, node, in_resources=False):
        if node.tag == "#text":
            return node
        if node.tag == "Style":
            theme, holder = self.style(node, in_resources)
            key = node.attrs.get(KEY)
            if key:
                self.keyed_classes[key] = holder
                m = re.search(r"StaticResource (\w+)\}", node.attrs.get("BasedOn", ""))
                self.based_on[key] = m.group(1) if m else None
            elif holder:
                warn(f"implicit style for {theme.attrs['TargetType']} has data triggers: {holder}")
            return theme
        if node.tag == "ControlTemplate":
            conv, trig, names = self.template(node)
            if trig:
                warn("free-standing template triggers dropped")
            return conv
        if node.tag in ("Storyboard", "BooleanToVisibilityConverter"):
            return None
        tag = node.tag
        if tag == "DropShadowEffect":
            tag = "DropShadowDirectionEffect"
        out = Node(tag)
        for k, v in node.attrs.items():
            fixed = fix_attr(tag, k, v)
            if fixed is not None:
                out.attrs[fixed[0]] = fixed[1]
        if tag == "c:RichTextBox":
            out.attrs.pop("TextChanged", None)  # every handler was empty
            out.attrs.pop("CaretBrush", None)
        if tag == "TextBox":
            out.attrs.setdefault("Text", "")  # null by default in Avalonia; the code expects WPF's empty string
        if tag == "ListBox":
            out.attrs.pop("HorizontalContentAlignment", None)
        if any("SystemColors." in v for v in node.attrs.values()):
            return None
        if tag == "Ellipse":
            out.attrs.pop("Stretch", None)  # Avalonia would stretch the outline and let its stroke overflow
        if tag.endswith(("Transform", "Brush", "GradientStop")):
            out.attrs.pop(NAME, None)  # transforms are not nameable in Avalonia
            # Avalonia already turns shapes about their middle, which is where every CenterX/CenterY upstream points.
            out.attrs.pop("CenterX", None)
            out.attrs.pop("CenterY", None)
        for k in node.kids:
            if k.tag == f"{node.tag}.Style" or k.tag == "FrameworkElement.Style":
                style = next((s for s in k.kids if s.tag == "Style"), None)
                if style is None:
                    warn("element style is not inline")
                    continue
                theme, holder = self.style(style, False)
                for name, expr in holder:
                    out.attrs[f"Classes.{name}"] = expr
                parent = re.search(r"StaticResource (\w+)\}", style.attrs.get("BasedOn", ""))
                if parent:
                    out.attrs.setdefault("__basekey", parent.group(1))
                out.kids.append(Node(f"{tag}.Theme", {}, [theme]))
            elif k.tag.endswith((".Triggers", "VisualStateManager.VisualStateGroups",
                                 ".ElementStyle", ".EditingElementStyle", ".CacheMode", ".HeaderStyle")):
                if k.tag.endswith(".Triggers"):
                    warn(f"{k.tag} dropped")
            elif k.tag.endswith(".Template") and any(g.tag == "ControlTemplate" for g in k.kids):
                conv, trig, names = self.template(next(g for g in k.kids if g.tag == "ControlTemplate"))
                conv.attrs.setdefault("TargetType", tag)
                out.kids.append(Node(f"{tag}.Template", {}, [conv]))
                holder = []
                styles = self.trigger_styles(trig, names, holder)
                for name, expr in holder:
                    out.attrs[f"Classes.{name}"] = expr
                for s in styles:
                    s.attrs["Selector"] = selector_type(tag) + s.attrs["Selector"][1:]
                if styles:
                    out.kids.append(Node(f"{tag}.Styles", {}, styles))
            elif k.tag.endswith("Hyperlink.TextDecorations"):
                continue
            elif tag == "c:Hyperlink" and k.tag == "Run":
                out.attrs["Text"] = k.attrs.get("Text", "") or "".join(g.text for g in k.kids)
            elif tag == "c:RichTextBox" and k.tag == "c:FlowDocument":
                out.kids.append(Node("c:RichTextBox.Document", {}, [self.element(k)]))
            else:
                conv = self.element(k, node.tag.endswith((".Resources", "ResourceDictionary")))
                if conv is None:
                    continue
                if conv.tag.startswith("FrameworkElement."):
                    conv.tag = f"{tag}.{conv.tag.split('.', 1)[1]}"
                m = re.match(r"([\w:]+)\.(\w+)$", conv.tag)
                if m:
                    renamed = fix_attr(m.group(1), m.group(2), "{x}")
                    if renamed is None:
                        continue
                    conv.tag = renamed[0] if "." in renamed[0] else f"{m.group(1)}.{renamed[0]}"
                    if conv.tag.startswith("DropShadowEffect"):
                        conv.tag = conv.tag.replace("DropShadowEffect", "DropShadowDirectionEffect")
                    if m.group(2) == "Resources" and not conv.kids:
                        continue
                out.kids.append(conv)
        return out

    def apply_keyed_classes(self, node):
        """Data triggers of a keyed style become class bindings on every user of that style."""
        for n in node.walk():
            keys = []
            m = re.match(r"\{(?:Static|Dynamic)Resource (\w+)\}$", n.attrs.get("Theme", ""))
            if m:
                keys.append(m.group(1))
            if "__basekey" in n.attrs:
                keys.append(n.attrs.pop("__basekey"))
            for key in keys:
                while key:
                    for name, expr in self.keyed_classes.get(key, []):
                        n.attrs.setdefault(f"Classes.{name}", expr)
                    key = self.based_on.get(key)
            for attr in ("RowTheme", "CellTheme", "ColumnHeaderTheme", "ItemContainerTheme"):
                m = re.match(r"\{StaticResource (\w+)\}$", n.attrs.get(attr, ""))
                if m and self.keyed_classes.get(m.group(1)):
                    warn(f"{attr} {m.group(1)} needs row classes: {self.keyed_classes[m.group(1)]}")

    def tick_columns(self, node):
        """Avalonia's own tick box column needs a second click, and can leave its boxes greyed out."""
        for kid in node.kids:
            self.tick_columns(kid)
        if node.tag.startswith("DataGridCheckBoxColumn."):
            node.tag = node.tag.replace("CheckBox", "Template")
        if node.tag == "DataGridCheckBoxColumn":
            node.tag = "DataGridTemplateColumn"
            path = re.search(r"Binding (\w+)", node.attrs.pop("Binding"))[1]
            box = Node("CheckBox", {"IsChecked": "{Binding %s, Mode=TwoWay}" % path, "Width": "16", "Height": "16",
                                    "Padding": "0", "HorizontalAlignment": "Center", "VerticalAlignment": "Center",
                                    "Focusable": "False"})
            node.kids.insert(0, Node("DataGridTemplateColumn.CellTemplate", {}, [Node("DataTemplate", {}, [box])]))

    def run(self):
        out = self.element(self.root)
        self.tick_columns(out)
        self.apply_keyed_classes(out)
        return out


def dump(node, depth=0):
    pad = "  " * depth
    if node.tag == "#text":
        return f"{pad}{escape(node.text)}\n"
    attrs = "".join(f"\n{pad}    {k}={quoteattr(v)}" if len(node.attrs) > 4 else f" {k}={quoteattr(v)}"
                    for k, v in node.attrs.items())
    if not node.kids:
        return f"{pad}<{node.tag}{attrs} />\n"
    if len(node.kids) == 1 and node.kids[0].tag == "#text":
        return f"{pad}<{node.tag}{attrs}>{escape(node.kids[0].text)}</{node.tag}>\n"
    return f"{pad}<{node.tag}{attrs}>\n" + "".join(dump(k, depth + 1) for k in node.kids) + f"{pad}</{node.tag}>\n"


def main(src, dst):
    root = Converter(load(ET.parse(src).getroot())).run()
    ns = {"xmlns": "https://github.com/avaloniaui", "xmlns:x": X, "xmlns:c": "using:WpfCompat",
          "xmlns:local": "using:WpfApp1", "xmlns:test1": "using:test1"}
    root.attrs = {**ns, **root.attrs}
    with open(dst, "w", encoding="utf-8") as f:
        f.write(dump(root))


if __name__ == "__main__":
    main(*sys.argv[1:3])
