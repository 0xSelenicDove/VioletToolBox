using System.Text;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Markup.Xaml;

namespace WpfApp1
{
    public partial class App : Avalonia.Application
    {
        [STAThread]
        public static int Main(string[] args)
        {
            Encoding.RegisterProvider(CodePagesEncodingProvider.Instance);
            MacTools.PrepareEnvironment();
            return Run(args);
        }

        private static int Run(string[] args)
        {
            var lifetime = new ClassicDesktopStyleApplicationLifetime { Args = args };
            using var exit = new CancellationTokenSource();
            lifetime.Exit += (_, _) => exit.Cancel();
            BuildAvaloniaApp().SetupWithLifetime(lifetime);

            int exitCode = 0;
            UiDispatcher.SurviveDisabledPresses(
                () => exitCode = lifetime.Start(args),
                () => Avalonia.Threading.Dispatcher.UIThread.MainLoop(exit.Token));
            return exitCode;
        }

        public static AppBuilder BuildAvaloniaApp() =>
            UseChineseFont(AppBuilder.Configure<App>().UsePlatformDetect().LogToTrace());

        /// <summary>The interface is mostly Chinese, so its font is chosen explicitly rather than by fallback.</summary>
        public static AppBuilder UseChineseFont(AppBuilder builder) =>
            builder.With(new Avalonia.Media.FontManagerOptions { DefaultFamilyName = "PingFang SC" });

        public override void Initialize() => AvaloniaXamlLoader.Load(this);

        public override void OnFrameworkInitializationCompleted()
        {
            if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime desktop)
            {
                desktop.ShutdownMode = ShutdownMode.OnMainWindowClose;
                desktop.MainWindow = new MainWindow();
            }
            base.OnFrameworkInitializationCompleted();
        }
    }
}
