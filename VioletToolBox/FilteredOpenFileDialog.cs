using System;
using System.Linq;

namespace WpfApp1
{
    /// <summary>Picks rawprogram files. Choosing an unrelated file is ignored.</summary>
    public static class FilteredOpenFileDialog
    {
        public static string[]? Show(Window owner, string title, string? initialDirectory, Func<string, bool> includeFile)
        {
            using var dialog = new WpfCompat.OpenFileDialog
            {
                Title = title,
                InitialDirectory = initialDirectory ?? "",
                Filter = "RawProgram XML (rawprogram*.xml)|rawprogram*.xml|所有文件 (*.*)|*.*",
                Multiselect = true
            };
            return dialog.ShowDialog(owner) == true ? dialog.FileNames.Where(includeFile).ToArray() : null;
        }
    }
}
