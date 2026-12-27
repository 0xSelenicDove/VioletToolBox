using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

namespace WpfApp1
{
    /// <summary>Folders the app reads from and writes to. The app bundle itself must stay unchanged.</summary>
    public static class AppPaths
    {
        /// <summary>Files shipped with the app.</summary>
        public static string Resources => AppContext.BaseDirectory;

        /// <summary>Writable folder for logs, temporary files and user supplied tools.</summary>
        public static string Data { get; } = Directory.CreateDirectory(Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),
            "Library", "Application Support", "VioletToolBox")).FullName;

        /// <summary>A support file: the user's copy in <see cref="Data"/> if there is one, else the one shipped with the app.</summary>
        public static string SupportFile(string name)
        {
            string own = Path.Combine(Data, name);
            return File.Exists(own) ? own : Path.Combine(Resources, name);
        }

        /// <summary>The volume a file is or will be stored on, including external disks.</summary>
        public static DriveInfo DriveFor(string path)
        {
            string? folder = Path.GetFullPath(path);
            while (folder != null && !Directory.Exists(folder))
                folder = Path.GetDirectoryName(folder);
            return new DriveInfo(folder ?? "/");
        }
    }

    /// <summary>Locates the command line programs the toolbox drives.</summary>
    public static class MacTools
    {
        private static readonly Dictionary<string, string[]> Aliases = new()
        {
            ["7z"] = ["7zz", "7z", "7za"],
            ["kptools"] = ["kptools-mac", "kptools"],
            ["ksud"] = ["ksud-aarch64-apple-darwin", "ksud"]
        };

        private static readonly Dictionary<string, string> Formulas = new()
        {
            ["adb"] = "android-platform-tools",
            ["fastboot"] = "android-platform-tools",
            ["scrcpy"] = "scrcpy",
            ["aria2c"] = "aria2",
            ["7z"] = "sevenzip"
        };

        public static IEnumerable<string> SearchFolders()
        {
            string home = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            yield return Path.Combine(AppPaths.Data, "tools");
            yield return Path.Combine(AppPaths.Resources, "tools");
            foreach (string variable in new[] { "ANDROID_HOME", "ANDROID_SDK_ROOT" })
            {
                if (Environment.GetEnvironmentVariable(variable) is { Length: > 0 } sdk)
                    yield return Path.Combine(sdk, "platform-tools");
            }
            yield return Path.Combine(home, "Library", "Android", "sdk", "platform-tools");
            yield return "/opt/homebrew/bin";
            yield return "/usr/local/bin";
            yield return "/opt/homebrew/share/android-commandlinetools/platform-tools";
            yield return "/usr/local/share/android-commandlinetools/platform-tools";
            foreach (string folder in (Environment.GetEnvironmentVariable("PATH") ?? "").Split(':', StringSplitOptions.RemoveEmptyEntries))
                yield return folder;
        }

        /// <summary>Full path of a tool. When it is missing, the path where the user can put it.</summary>
        public static string Find(string name) => Find(name, SearchFolders());

        internal static string Find(string name, IEnumerable<string> folders)
        {
            string tool = name.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) ? name[..^4] : name;
            string[] names = Aliases.GetValueOrDefault(tool, [tool]);
            return folders.SelectMany(folder => names.Select(n => Path.Combine(folder, n))).FirstOrDefault(File.Exists)
                ?? Path.Combine(AppPaths.Data, "tools", names[0]);
        }

        public static bool IsAvailable(string name) => File.Exists(Find(name));

        /// <summary>Tells the user how to get a missing tool.</summary>
        public static string InstallHint(string name) => Formulas.TryGetValue(name, out string? formula)
            ? $"未找到 {name}，请在终端运行：brew install {formula}"
            : $"未找到 {name}，请将 macOS 版放到：{Find(name)}";

        /// <summary>Lets scripts and scrcpy find the same adb and fastboot the app uses.
        /// Apps opened from Finder do not inherit the shell's PATH.</summary>
        public static void PrepareEnvironment()
        {
            IEnumerable<string> folders = SearchFolders().Where(Directory.Exists).Distinct();
            Environment.SetEnvironmentVariable("PATH", string.Join(':', folders));
            string adb = Find("adb");
            if (File.Exists(adb))
                Environment.SetEnvironmentVariable("ADB", adb);
        }
    }
}
