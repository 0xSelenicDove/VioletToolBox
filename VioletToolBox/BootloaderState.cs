namespace WpfApp1
{
    /// <summary>
    /// Works out the bootloader state of a running phone. Root managers such as Magisk rewrite the lock
    /// properties to "locked", but a locked bootloader would not have started a rooted system.
    /// </summary>
    public static class BootloaderState
    {
        public const string Unlocked = "已解锁";
        public const string UnlockedByRoot = "已解锁（检测到 Root）";
        public const string Locked = "未解锁";
        public const string Unknown = "--";

        /// <summary>Prints the path of a root program, or nothing. It does not ask for root.</summary>
        public const string FindRootCommand = "shell \"command -v su || command -v magisk\"";

        public static string Describe(string unlocked, string flashLocked, string deviceState, string rootPath)
        {
            string text = (unlocked.Trim(), flashLocked.Trim(), deviceState.Trim().ToLowerInvariant()) switch
            {
                ("1", _, _) => Unlocked,
                ("0", _, _) => Locked,
                (_, "0", _) => Unlocked,
                (_, "1", _) => Locked,
                (_, _, "unlocked") => Unlocked,
                (_, _, "locked") => Locked,
                _ => Unknown
            };
            bool isRooted = rootPath.Trim().StartsWith('/');
            return text == Locked && isRooted ? UnlockedByRoot : text;
        }
    }
}
