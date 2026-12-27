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
            return BuildAvaloniaApp().StartWithClassicDesktopLifetime(args);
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
