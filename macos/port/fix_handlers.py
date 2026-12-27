"""Give each event handler named in the AXAML views the argument type its Avalonia event passes."""
import glob, re
ARGS = {"PointerPressed": "PointerPressedEventArgs", "PointerReleased": "PointerReleasedEventArgs",
        "DoubleTapped": "TappedEventArgs", "Closing": "WindowClosingEventArgs"}
want = {}
for f in glob.glob("VioletToolBox/**/*.axaml", recursive=True):
    for event, handler in re.findall(r'\b(%s)="(\w+)"' % "|".join(ARGS), open(f, encoding="utf-8").read()):
        want.setdefault(handler, set()).add(ARGS[event])
for f in glob.glob("VioletToolBox/**/*.cs", recursive=True):
    s = old = open(f, encoding="utf-8", newline="").read()
    for handler, kinds in want.items():
        if len(kinds) == 1:
            s = re.sub(r"(void %s\(\s*object\??\s+\w+,\s*)[\w.]+(\s+\w+\))" % handler, r"\1%s\2" % next(iter(kinds)), s)
        else:
            print("mixed use:", handler, kinds)
    if s != old:
        open(f, "w", encoding="utf-8", newline="").write(s)
