using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Text.RegularExpressions;

namespace WpfApp1
{
    /// <summary>
    /// Finds phones in Qualcomm 9008 mode. macOS creates no serial port for them, so the USB
    /// location takes the place of the Windows COM port name.
    /// </summary>
    internal static class EdlUsb
    {
        private const int QualcommVendorId = 0x05C6;
        private const int EmergencyDownloadProductId = 0x9008;
        private const int QueryTimeoutMs = 3000;
        private static readonly TimeSpan CacheLifetime = TimeSpan.FromSeconds(2);
        private static readonly object Sync = new();
        private static IReadOnlyList<(string Id, string Name)> _devices = [];
        private static long _readAt;

        /// <summary>Every EDL read, write and erase stops here. Sending data over an untested USB
        /// connection could leave a phone unable to start.</summary>
        public const string UnsupportedNotice =
            "macOS 版的 EDL 读写尚未在真机上验证，为避免损坏设备，暂不开放";

        /// <summary>Turn on only after EDL has been tested on macOS with a real phone.</summary>
        public static bool IsSupported => false;

        /// <summary>Stands in for opening the device's serial port, which macOS does not provide.</summary>
        internal static System.IO.Ports.SerialPort OpenPort(string? portName) =>
            throw new PlatformNotSupportedException(UnsupportedNotice);

        /// <summary>Stands in for locating Qualcomm's flashing programs.</summary>
        internal static string RequireTool(string name) =>
            throw new PlatformNotSupportedException(UnsupportedNotice);

        /// <summary>Connected devices. Callers poll often, so results are reused briefly.</summary>
        public static IReadOnlyList<(string Id, string Name)> FindDevices()
        {
            lock (Sync)
            {
                if (_readAt == 0 || Stopwatch.GetElapsedTime(_readAt) > CacheLifetime)
                {
                    _devices = Parse(QueryUsbRegistry());
                    _readAt = Stopwatch.GetTimestamp();
                }
                return _devices;
            }
        }

        /// <summary>Reads the text form of the IOKit USB registry, one block per device.</summary>
        internal static IReadOnlyList<(string Id, string Name)> Parse(string registry)
        {
            var devices = new List<(string, string)>();
            foreach (string block in Regex.Split(registry, @"(?=\+-o )"))
            {
                if (Number(block, "idVendor") != QualcommVendorId || Number(block, "idProduct") != EmergencyDownloadProductId)
                    continue;
                string id = $"USB-{Number(block, "locationID") ?? 0:X8}";
                devices.Add((id, $"Qualcomm HS-USB QDLoader 9008 ({id})"));
            }
            return devices;
        }

        private static long? Number(string block, string key)
        {
            Match match = Regex.Match(block, $"\"{key}\" = (\\d+)");
            return match.Success ? long.Parse(match.Groups[1].Value) : null;
        }

        private static string QueryUsbRegistry()
        {
            using var process = Process.Start(new ProcessStartInfo("/usr/sbin/ioreg", "-p IOUSB -l -w 0")
            {
                RedirectStandardOutput = true,
                UseShellExecute = false
            });
            if (process == null)
                return string.Empty;
            string output = process.StandardOutput.ReadToEnd();
            process.WaitForExit(QueryTimeoutMs);
            return output;
        }
    }
}
