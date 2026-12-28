namespace WpfApp1
{
    /// <summary>Decides whether a partition can be copied. The copy is first written to the phone's own storage,
    /// so one larger than the free space there would fill the phone.</summary>
    public static class PartitionSpace
    {
        /// <summary>Kept free on both sides, because a full phone or Mac stops working properly.</summary>
        private const long ReserveBytes = 1L << 30;

        public const string UnknownNotice = "无法确认分区大小或手机剩余空间，为避免占满手机存储，已跳过";

        /// <summary>Prints the partition's size in bytes, then the phone's free space.</summary>
        internal static string Query(string partitionPath) =>
            $"shell \"su -c 'blockdev --getsize64 {partitionPath}'; df -k /sdcard\"";

        internal static (long PartitionBytes, long PhoneFreeBytes)? Parse(string answer)
        {
            string[] lines = answer.Split(['\r', '\n'], StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
            if (lines.Length < 2 || !long.TryParse(lines[0], out long partitionBytes) || partitionBytes <= 0)
                return null;

            string[] storage = lines[^1].Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries);
            return storage.Length >= 6 && long.TryParse(storage[3], out long freeKilobytes)
                ? (partitionBytes, freeKilobytes * 1024)
                : null;
        }

        internal static string? Problem(long partitionBytes, long phoneFreeBytes, long macFreeBytes)
        {
            if (partitionBytes > phoneFreeBytes - ReserveBytes)
                return Shortage("手机", partitionBytes, phoneFreeBytes);
            return partitionBytes > macFreeBytes - ReserveBytes ? Shortage("电脑", partitionBytes, macFreeBytes) : null;
        }

        private static string Shortage(string place, long neededBytes, long freeBytes) =>
            $"{place}空间不足，已跳过：分区 {Gigabytes(neededBytes)}，{place}剩余 {Gigabytes(freeBytes)}（需另外保留 {Gigabytes(ReserveBytes)}）";

        private static string Gigabytes(long bytes) =>
            (bytes / (double)(1L << 30)).ToString("0.##", System.Globalization.CultureInfo.InvariantCulture) + " GB";
    }
}
