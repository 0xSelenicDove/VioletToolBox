using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Threading.Tasks;

namespace WpfApp1
{
    /// <summary>macOS counterparts of the Explorer, cmd, taskkill and PowerShell calls.</summary>
    public static class MacShell
    {
        private const int KillTimeoutMs = 3000;
        private static readonly string[] KernelNames = ["Image", "Image.gz", "Image.lz4", "Image.lz4-dtb", "Image.gz-dtb", "zImage", "kernel"];

        public static void OpenFolder(string folder) => Run("/usr/bin/open", folder);

        /// <summary>Selects a file in Finder.</summary>
        public static void Reveal(string file) => Run("/usr/bin/open", "-R", file);

        public static void OpenTerminal(string folder) => Run("/usr/bin/open", "-a", "Terminal", folder);

        /// <summary>System Information shows the connected USB devices.</summary>
        public static void OpenUsbDeviceList() => Run("/usr/bin/open", "-a", "System Information");

        /// <summary>Ends programs with exactly this name.</summary>
        public static void Kill(string programName)
        {
            using Process process = Start("/usr/bin/pkill", null, "-x", programName);
            process.WaitForExit(KillTimeoutMs);
        }

        /// <summary>Points the active network service at the given DNS servers after asking for an administrator password.</summary>
        public static async Task<(int ExitCode, string Output)> SetDnsAsync(params string[] servers)
        {
            string script = "dev=$(/sbin/route -n get default | /usr/bin/awk '/interface:/{print $2}'); " +
                "svc=$(/usr/sbin/networksetup -listnetworkserviceorder | /usr/bin/grep -B1 \"Device: $dev)\" | /usr/bin/head -1 | /usr/bin/sed -E 's/^\\([0-9*]+\\) //'); " +
                "[ -n \"$svc\" ] || { echo \"没有找到正在使用的网络服务\"; exit 1; }; " +
                $"/usr/sbin/networksetup -setdnsservers \"$svc\" {string.Join(' ', servers)} && /usr/bin/dscacheutil -flushcache && /usr/bin/killall -HUP mDNSResponder";
            string quoted = script.Replace("\\", "\\\\").Replace("\"", "\\\"");
            return await CaptureAsync("/usr/bin/osascript", null, "-e", $"do shell script \"{quoted}\" with administrator privileges");
        }

        /// <summary>Finds the shell script Xiaomi packages ship next to each Windows batch file.</summary>
        public static string? ShellScriptFor(string batchFile)
        {
            string script = Path.ChangeExtension(batchFile, ".sh");
            return File.Exists(script) ? script : null;
        }

        /// <summary>Puts the kernel from an unpacked AnyKernel3 archive into a boot image.</summary>
        public static async Task ReplaceKernelAsync(string magiskboot, string ak3Folder, string bootImage, string outputImage, Action<string> log)
        {
            string kernel = KernelNames.Select(name => Path.Combine(ak3Folder, name)).FirstOrDefault(File.Exists)
                ?? throw new FileNotFoundException("AnyKernel3 压缩包中没有找到内核文件（Image）");
            string work = Directory.CreateDirectory(Path.Combine(ak3Folder, "repack")).FullName;

            async Task Step(params string[] arguments)
            {
                (int exitCode, string output) = await CaptureAsync(magiskboot, work, arguments);
                foreach (string line in output.Split('\n', StringSplitOptions.RemoveEmptyEntries))
                    log(line);
                if (exitCode != 0)
                    throw new InvalidOperationException($"magiskboot {arguments[0]} 失败，退出码: {exitCode}");
            }

            await Step("unpack", bootImage);
            string target = Path.Combine(work, "kernel");
            if (!File.Exists(target))
                throw new InvalidOperationException("该镜像不包含内核");
            File.Delete(target);
            if (Path.GetExtension(kernel).Length > 0)
                await Step("decompress", kernel, target);
            else
                File.Copy(kernel, target);
            await Step("repack", bootImage, outputImage);
        }

        internal static async Task<(int ExitCode, string Output)> CaptureAsync(string program, string? folder, params string[] arguments)
        {
            using Process process = Start(program, folder, arguments);
            Task<string> output = process.StandardOutput.ReadToEndAsync();
            Task<string> error = process.StandardError.ReadToEndAsync();
            await process.WaitForExitAsync();
            return (process.ExitCode, await output + await error);
        }

        private static void Run(string program, params string[] arguments)
        {
            using Process process = Start(program, null, arguments);
        }

        private static Process Start(string program, string? folder, params string[] arguments)
        {
            var info = new ProcessStartInfo(program)
            {
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                WorkingDirectory = folder ?? ""
            };
            foreach (string argument in arguments)
                info.ArgumentList.Add(argument);
            return Process.Start(info) ?? throw new InvalidOperationException($"无法启动 {program}");
        }
    }
}
