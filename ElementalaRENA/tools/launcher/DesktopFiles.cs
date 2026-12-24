using System;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;

// What the launcher puts on the desktop: the problem report and the shortcut.
static class DesktopFiles
{
    // Zips the game's logs with the version numbers. Only saved here, never sent.
    public static string SaveReport(string logs, string desktop, Manifest installed)
    {
        string path = Path.Combine(desktop, "Elemental Arena report " + DateTime.Now.ToString("yyyy-MM-dd HH.mm.ss", CultureInfo.InvariantCulture) + ".zip");
        using (ZipArchive zip = new ZipArchive(File.Create(path), ZipArchiveMode.Create))
        {
            string[] found = Directory.Exists(logs) ? Directory.GetFiles(logs, "*.log") : new string[0];
            using (StreamWriter about = new StreamWriter(zip.CreateEntry("report.txt").Open()))
            {
                about.WriteLine("Game version: " + (installed == null ? "not installed" : installed.version));
                about.WriteLine("Windows: " + Environment.OSVersion.Version);
                about.WriteLine("Game logs: " + found.Length);
            }
            foreach (string log in found)
                using (Stream from = new FileStream(log, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))   // the game may be running
                using (Stream to = zip.CreateEntry(Path.GetFileName(log)).Open())
                    from.CopyTo(to);
        }
        return path;
    }

    // Links to a copy in the install folder, so clearing Downloads doesn't break the shortcut.
    public static void AddShortcut(string launcher, string root, string desktop)
    {
        string home = Path.Combine(root, Updater.LauncherExe);
        if (!string.Equals(Path.GetFullPath(launcher), Path.GetFullPath(home), StringComparison.OrdinalIgnoreCase)) File.Copy(launcher, home, true);
        IShellLinkW link = (IShellLinkW)new ShellLink();
        link.SetPath(home);
        link.SetWorkingDirectory(root);
        ((IPersistFile)link).Save(Path.Combine(desktop, "Elemental Arena.lnk"), true);
    }
}

[ComImport, Guid("00021401-0000-0000-C000-000000000046")]
class ShellLink { }

// Windows' own shortcut interface; the order of the methods is fixed. (WScript.Shell is shorter but breaks on non-Latin user names.)
[ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("000214F9-0000-0000-C000-000000000046")]
interface IShellLinkW
{
    void GetPath(IntPtr path, int size, IntPtr data, uint flags);
    void GetIDList(out IntPtr list);
    void SetIDList(IntPtr list);
    void GetDescription(IntPtr text, int size);
    void SetDescription([MarshalAs(UnmanagedType.LPWStr)] string text);
    void GetWorkingDirectory(IntPtr folder, int size);
    void SetWorkingDirectory([MarshalAs(UnmanagedType.LPWStr)] string folder);
    void GetArguments(IntPtr arguments, int size);
    void SetArguments([MarshalAs(UnmanagedType.LPWStr)] string arguments);
    void GetHotkey(out short key);
    void SetHotkey(short key);
    void GetShowCmd(out int show);
    void SetShowCmd(int show);
    void GetIconLocation(IntPtr path, int size, out int index);
    void SetIconLocation([MarshalAs(UnmanagedType.LPWStr)] string path, int index);
    void SetRelativePath([MarshalAs(UnmanagedType.LPWStr)] string path, uint reserved);
    void Resolve(IntPtr window, uint flags);
    void SetPath([MarshalAs(UnmanagedType.LPWStr)] string path);
}
