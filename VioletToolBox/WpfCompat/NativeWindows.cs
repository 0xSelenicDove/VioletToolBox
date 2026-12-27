using System.Runtime.InteropServices;

namespace WpfCompat;

/// <summary>Finds the on-screen position of another process's window through CoreGraphics.
/// Window bounds, unlike window titles, need no screen recording permission.</summary>
public static class NativeWindows
{
    private const string CoreGraphics = "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics";
    private const string CoreFoundation = "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation";
    private const uint OnScreenOnly = 1;
    private const uint ExcludeDesktop = 16;
    private const int CFNumberInt32 = 3;
    private const uint Utf8 = 0x08000100;
    private const double MinimumWindowSize = 100;

    [StructLayout(LayoutKind.Sequential)]
    private struct CGRect
    {
        public double X, Y, Width, Height;
    }

    [DllImport(CoreGraphics)] private static extern IntPtr CGWindowListCopyWindowInfo(uint option, uint relativeTo);
    [DllImport(CoreGraphics)] [return: MarshalAs(UnmanagedType.I1)]
    private static extern bool CGRectMakeWithDictionaryRepresentation(IntPtr dictionary, out CGRect rect);
    [DllImport(CoreFoundation)] private static extern nint CFArrayGetCount(IntPtr array);
    [DllImport(CoreFoundation)] private static extern IntPtr CFArrayGetValueAtIndex(IntPtr array, nint index);
    [DllImport(CoreFoundation)] private static extern IntPtr CFDictionaryGetValue(IntPtr dictionary, IntPtr key);
    [DllImport(CoreFoundation)] [return: MarshalAs(UnmanagedType.I1)]
    private static extern bool CFNumberGetValue(IntPtr number, nint type, out int value);
    [DllImport(CoreFoundation)]
    private static extern IntPtr CFStringCreateWithCString(IntPtr allocator, [MarshalAs(UnmanagedType.LPUTF8Str)] string text, uint encoding);
    [DllImport(CoreFoundation)] private static extern void CFRelease(IntPtr value);

    private static readonly Lazy<(IntPtr Pid, IntPtr Bounds, IntPtr Layer)> Keys = new(() =>
        (Key("kCGWindowOwnerPID"), Key("kCGWindowBounds"), Key("kCGWindowLayer")));

    private static IntPtr Key(string name) => CFStringCreateWithCString(IntPtr.Zero, name, Utf8);

    /// <summary>Bounds in points from the top left of the main screen, or null when no window is visible.</summary>
    public static Rect? BoundsOf(int processId)
    {
        IntPtr windows = CGWindowListCopyWindowInfo(OnScreenOnly | ExcludeDesktop, 0);
        if (windows == IntPtr.Zero)
            return null;
        try
        {
            nint count = CFArrayGetCount(windows);
            for (nint i = 0; i < count; i++)
            {
                IntPtr info = CFArrayGetValueAtIndex(windows, i);
                if (Number(info, Keys.Value.Pid) != processId || Number(info, Keys.Value.Layer) != 0)
                    continue;
                IntPtr bounds = CFDictionaryGetValue(info, Keys.Value.Bounds);
                if (bounds != IntPtr.Zero && CGRectMakeWithDictionaryRepresentation(bounds, out CGRect r)
                    && r.Width >= MinimumWindowSize && r.Height >= MinimumWindowSize)
                    return new Rect(r.X, r.Y, r.Width, r.Height);
            }
            return null;
        }
        finally
        {
            CFRelease(windows);
        }
    }

    private static int? Number(IntPtr dictionary, IntPtr key)
    {
        IntPtr number = CFDictionaryGetValue(dictionary, key);
        return number != IntPtr.Zero && CFNumberGetValue(number, CFNumberInt32, out int value) ? value : null;
    }
}
