using Avalonia.Threading;

namespace WpfCompat;

/// <summary>WPF-shaped facade over Avalonia's UI thread dispatcher.</summary>
public sealed class UiDispatcher
{
    /// <summary>Lets work at the given priority run before continuing.</summary>
    public static async Task Yield(DispatcherPriority priority) =>
        await Dispatcher.UIThread.InvokeAsync(static () => { }, priority);

    public static UiDispatcher Current { get; } = new();

    private static Dispatcher Ui => Dispatcher.UIThread;

    public bool CheckAccess() => Ui.CheckAccess();
    public bool HasShutdownStarted { get; internal set; }
    public bool HasShutdownFinished => HasShutdownStarted;

    public void Invoke(Action action) => Ui.Invoke(action);
    public void Invoke(Action action, DispatcherPriority priority) => Ui.Invoke(action, priority);
    public void Invoke(DispatcherPriority priority, Action action) => Ui.Invoke(action, priority);
    public T Invoke<T>(Func<T> func) => Ui.Invoke(func);
    public T Invoke<T>(Func<T> func, DispatcherPriority priority) => Ui.Invoke(func, priority);

    public DispatcherOperation BeginInvoke(Action action) => Ui.InvokeAsync(action);
    public DispatcherOperation BeginInvoke(Action action, DispatcherPriority priority) => Ui.InvokeAsync(action, priority);
    public DispatcherOperation BeginInvoke(DispatcherPriority priority, Action action) => Ui.InvokeAsync(action, priority);

    public DispatcherOperation InvokeAsync(Action action) => Ui.InvokeAsync(action);
    public DispatcherOperation InvokeAsync(Action action, DispatcherPriority priority) => Ui.InvokeAsync(action, priority);
    public DispatcherOperation<T> InvokeAsync<T>(Func<T> func) => Ui.InvokeAsync(func, DispatcherPriority.Normal);
    public DispatcherOperation<T> InvokeAsync<T>(Func<T> func, DispatcherPriority priority) => Ui.InvokeAsync(func, priority);

    /// <summary>Runs an event loop, resuming it when VoiceOver or a script presses a greyed-out control.
    /// Avalonia reports that press as an error that ends the loop, which would close the app.</summary>
    internal static void SurviveDisabledPresses(Action start, Action resume)
    {
        Action loop = start;
        while (true)
        {
            try
            {
                loop();
                return;
            }
            catch (Avalonia.Automation.ElementNotEnabledException error)
            {
                System.Diagnostics.Trace.TraceWarning($"Ignored a press on a disabled control: {error.Message}");
                loop = resume;
            }
        }
    }

    /// <summary>Blocks the caller while still pumping UI events, like a WPF modal call.</summary>
    internal static T Wait<T>(Func<Task<T>> start)
    {
        if (!Ui.CheckAccess())
            return Ui.InvokeAsync(start).GetAwaiter().GetResult();

        Task<T> task = start();
        if (!task.IsCompleted)
        {
            var frame = new DispatcherFrame();
            task.ContinueWith(_ => frame.Continue = false, TaskScheduler.FromCurrentSynchronizationContext());
            SurviveDisabledPresses(() => Ui.PushFrame(frame), () => Ui.PushFrame(frame));
        }
        return task.GetAwaiter().GetResult();
    }
}
