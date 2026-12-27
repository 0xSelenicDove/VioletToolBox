using Avalonia.Platform.Storage;

namespace WpfCompat;

public enum DialogResult { None, OK, Cancel, Abort, Retry, Ignore, Yes, No }

public abstract class FileDialogBase : IDisposable
{
    public string Title { get; set; } = "";
    public string Filter { get; set; } = "";
    public int FilterIndex { get; set; } = 1;
    public string FileName { get; set; } = "";
    public string[] FileNames { get; protected set; } = [];
    public string InitialDirectory { get; set; } = "";
    public string DefaultExt { get; set; } = "";
    public bool CheckFileExists { get; set; } = true;
    public bool CheckPathExists { get; set; } = true;
    public bool RestoreDirectory { get; set; }
    public bool AddExtension { get; set; } = true;
    public bool OverwritePrompt { get; set; } = true;
    public bool ValidateNames { get; set; } = true;
    public bool DereferenceLinks { get; set; } = true;
    public string SafeFileName => Path.GetFileName(FileName);

    public bool? ShowDialog(Window? owner = null) => UiDispatcher.Wait(() => PickAsync(Provider(owner)));

    public void Dispose() { }

    protected abstract Task<bool> PickAsync(IStorageProvider provider);

    internal static IStorageProvider Provider(Window? owner) =>
        (owner ?? AppHost.ActiveWindow ?? throw new InvalidOperationException("没有可用的主窗口")).StorageProvider;

    internal static async Task<IStorageFolder?> FolderAsync(IStorageProvider provider, string path) =>
        Directory.Exists(path) ? await provider.TryGetFolderFromPathAsync(path) : null;

    /// <summary>Parses "Name|*.a;*.b|Name2|*.*" into Avalonia file types.</summary>
    internal static List<FilePickerFileType> ParseFilter(string filter)
    {
        string[] parts = filter.Split('|', StringSplitOptions.TrimEntries);
        var types = new List<FilePickerFileType>();
        for (int i = 0; i + 1 < parts.Length; i += 2)
        {
            string[] patterns = parts[i + 1].Split(';', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
                .Select(p => p == "*.*" ? "*" : p).ToArray();
            types.Add(patterns.Contains("*") ? FilePickerFileTypes.All : new FilePickerFileType(parts[i]) { Patterns = patterns });
        }
        return types;
    }
}

public sealed class OpenFileDialog : FileDialogBase
{
    public bool Multiselect { get; set; }

    protected override async Task<bool> PickAsync(IStorageProvider provider)
    {
        IReadOnlyList<IStorageFile> files = await provider.OpenFilePickerAsync(new FilePickerOpenOptions
        {
            Title = Title,
            AllowMultiple = Multiselect,
            FileTypeFilter = ParseFilter(Filter),
            SuggestedStartLocation = await FolderAsync(provider, InitialDirectory)
        });
        FileNames = files.Select(f => f.TryGetLocalPath()).OfType<string>().ToArray();
        if (FileNames.Length == 0)
            return false;
        FileName = FileNames[0];
        return true;
    }
}

public sealed class SaveFileDialog : FileDialogBase
{
    protected override async Task<bool> PickAsync(IStorageProvider provider)
    {
        IStorageFile? file = await provider.SaveFilePickerAsync(new FilePickerSaveOptions
        {
            Title = Title,
            SuggestedFileName = Path.GetFileName(FileName),
            DefaultExtension = DefaultExt.TrimStart('.'),
            FileTypeChoices = ParseFilter(Filter),
            ShowOverwritePrompt = OverwritePrompt,
            SuggestedStartLocation = await FolderAsync(provider, InitialDirectory)
        });
        if (file?.TryGetLocalPath() is not { } path)
            return false;
        FileName = path;
        FileNames = [path];
        return true;
    }
}

public sealed class FolderBrowserDialog : IDisposable
{
    public string Description { get; set; } = "";
    public string SelectedPath { get; set; } = "";
    public string InitialDirectory { get; set; } = "";
    public bool ShowNewFolderButton { get; set; } = true;
    public bool UseDescriptionForTitle { get; set; }
    public Environment.SpecialFolder RootFolder { get; set; }

    public DialogResult ShowDialog(Window? owner = null) => UiDispatcher.Wait(async () =>
    {
        IStorageProvider provider = FileDialogBase.Provider(owner);
        IReadOnlyList<IStorageFolder> folders = await provider.OpenFolderPickerAsync(new FolderPickerOpenOptions
        {
            Title = Description,
            SuggestedStartLocation = await FileDialogBase.FolderAsync(provider,
                SelectedPath.Length > 0 ? SelectedPath : InitialDirectory)
        });
        if (folders.FirstOrDefault()?.TryGetLocalPath() is not { } path)
            return DialogResult.Cancel;
        SelectedPath = path;
        return DialogResult.OK;
    });

    public void Dispose() { }
}

public sealed class OpenFolderDialog
{
    public string Title { get; set; } = "";
    public string InitialDirectory { get; set; } = "";
    public string FolderName { get; private set; } = "";

    public bool? ShowDialog(Window? owner = null)
    {
        using var dialog = new FolderBrowserDialog { Description = Title, InitialDirectory = InitialDirectory };
        if (dialog.ShowDialog(owner) != DialogResult.OK)
            return false;
        FolderName = dialog.SelectedPath;
        return true;
    }
}
