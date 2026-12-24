using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

[assembly: AssemblyTitle("Elemental Arena Launcher")]
[assembly: AssemblyProduct("Elemental Arena")]

static class Program
{
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware();

    // Test options: --feed <folder url>  --dir <install folder>  --desktop <folder>  --logs <folder>
    //   --headless (no window, exit code): updates, or with --repair, --report or --shortcut does that
    [STAThread]
    static int Main(string[] args)
    {
        string feed = null;
        string root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ElementalArena");
        string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
        string logs = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Godot", "app_userdata", "Elemental Arena", "logs");
        bool headless = false;
        string task = "";
        for (int i = 0; i < args.Length; i++)
        {
            if (args[i] == "--feed" && i + 1 < args.Length) feed = args[++i];
            else if (args[i] == "--dir" && i + 1 < args.Length) root = args[++i];
            else if (args[i] == "--desktop" && i + 1 < args.Length) desktop = args[++i];
            else if (args[i] == "--logs" && i + 1 < args.Length) logs = args[++i];
            else if (args[i] == "--headless") headless = true;
            else if (args[i] == "--repair" || args[i] == "--report" || args[i] == "--shortcut") task = args[i];
        }
        Updater updater = new Updater(root, feed, Application.ExecutablePath);
        if (headless)
        {
            try
            {
                if (task == "--report") DesktopFiles.SaveReport(logs, desktop, updater.Installed());
                else if (task == "--shortcut") DesktopFiles.AddShortcut(Application.ExecutablePath, root, desktop);
                else updater.Update(task == "--repair");
                if (!updater.LauncherReplaced) return 0;
                using (Process next = Restart(args)) { next.WaitForExit(); return next.ExitCode; }
            }
            catch (Exception error) { Console.Error.WriteLine(LauncherWindow.Explain(error)); return 1; }
        }
        bool first;
        using (new Mutex(true, "ElementalArenaLauncher", out first))
        {
            if (!first) return 0;   // already open; two would write the same files
            SetProcessDPIAware();
            Application.EnableVisualStyles();
            Application.Run(new LauncherWindow(updater, desktop, logs));
        }
        if (updater.LauncherReplaced)   // only now: the new one stops while this one still holds the mutex
        {
            try { Restart(args).Dispose(); }
            catch (System.ComponentModel.Win32Exception) { MessageBox.Show("The launcher was updated. Please open it again.", "Elemental Arena"); }
        }
        return 0;
    }

    static Process Restart(string[] args)
    {
        string line = args.Length == 0 ? "" : "\"" + string.Join("\" \"", args) + "\"";
        return Process.Start(new ProcessStartInfo(Application.ExecutablePath, line) { UseShellExecute = false });
    }
}

class LauncherWindow : Form
{
    readonly Updater updater;
    readonly string desktop, logs, shortcutAsked;
    readonly Bitmap scene, stroke;
    readonly float scale;
    readonly Label heading, version, status;
    readonly NotesView notes;
    readonly SealButton action;
    readonly LinkLabel repair, report;
    double progress;
    bool canPlay;

    public LauncherWindow(Updater gameUpdater, string desktopFolder, string logFolder)
    {
        updater = gameUpdater;
        desktop = desktopFolder;
        logs = logFolder;
        shortcutAsked = Path.Combine(updater.Root, "shortcut_asked.txt");
        using (Graphics screen = CreateGraphics()) scale = screen.DpiX / 96f;
        AutoScaleMode = AutoScaleMode.None;
        Text = "Elemental Arena";
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        ClientSize = new Size(Px(960), Px(540));
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        BackColor = Ink.Ground;
        DoubleBuffered = true;
        scene = Ink.Picture("background.jpg", ClientSize);
        stroke = Ink.Picture("stroke.png", Stroke.Size);

        heading = Lettering(Place(86, 302, 360, 50), Ink.Brush(Px(24)), Ink.Seal, ContentAlignment.MiddleLeft);
        version = Lettering(Place(440, 306, 112, 44), Ink.Pen(Px(12)), Ink.Soft, ContentAlignment.MiddleRight);
        heading.BackColor = version.BackColor = Ink.Ground;
        notes = new NotesView { Bounds = Place(88, 356, 466, 150), Font = Ink.Pen(Px(14)) };
        status = Lettering(Place(62, 522, 640, 64), Ink.Pen(Px(14.5f)), Ink.Black, ContentAlignment.BottomLeft);
        action = new SealButton(scene, Place(1036, 546, 188, 144)) { Font = Ink.Brush(Px(37)) };
        action.Click += delegate { if (canPlay) Play(); else StartUpdate(false); };
        repair = SmallLink("Repair", 62, delegate { StartUpdate(true); });
        report = SmallLink("Report a problem", 154, delegate { SaveReport(); });
        Controls.AddRange(new Control[] { heading, version, notes, status, action, repair, report });
        AcceptButton = action;
        Shown += delegate { StartUpdate(false); };
    }

    int Px(float value) { return (int)Math.Round(value * scale); }
    // From the menus' 1280 x 720, the numbers launcher_art.gd paints with.
    Rectangle Place(float x, float y, float w, float h) { return new Rectangle(Px(x * 0.75f), Px(y * 0.75f), Px(w * 0.75f), Px(h * 0.75f)); }
    Rectangle Stroke { get { return Place(58, 584, 576, 32); } }

    static Label Lettering(Rectangle place, Font font, Color color, ContentAlignment align)
    {
        return new InkLabel { Bounds = place, Font = font, ForeColor = color, BackColor = Color.Transparent, TextAlign = align, UseCompatibleTextRendering = true };
    }

    LinkLabel SmallLink(string text, int x, LinkLabelLinkClickedEventHandler clicked)
    {
        LinkLabel link = new InkLink { Text = text, Location = Place(x, 632, 0, 0).Location, AutoSize = true, Font = Ink.Pen(Px(13.5f)),
            BackColor = Color.Transparent, LinkColor = Ink.Soft, ActiveLinkColor = Ink.Seal, DisabledLinkColor = Color.FromArgb(140, 146, 148),
            LinkBehavior = LinkBehavior.HoverUnderline, UseCompatibleTextRendering = true };
        link.LinkClicked += clicked;
        return link;
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        e.Graphics.DrawImageUnscaled(scene, 0, 0);
        Rectangle painted = Stroke;
        painted.Width = (int)(painted.Width * progress);
        e.Graphics.SetClip(painted, System.Drawing.Drawing2D.CombineMode.Intersect);
        e.Graphics.DrawImageUnscaled(stroke, painted.Location);
    }

    void StartUpdate(bool repairing)
    {
        canPlay = false;
        repair.Links[0].Enabled = false;   // not the label itself: Windows would emboss it
        action.Enabled = false;
        action.Text = "Play";
        updater.Progress = delegate(string text, double value) { OnWindow(delegate { ShowProgress(text, value); }); };
        updater.Found = delegate(Manifest latest) { OnWindow(delegate { ShowNotes(latest); }); };
        Thread worker = new Thread(delegate()
        {
            Manifest manifest = null;
            string problem = null;
            try { manifest = updater.Update(repairing); }
            catch (Exception error) { problem = Explain(error); }
            OnWindow(delegate { Finish(manifest, problem, repairing); });
        });
        worker.IsBackground = true;   // closing the window stops it; the next start carries on
        worker.Start();
    }

    void OnWindow(MethodInvoker work)
    {
        try { BeginInvoke(work); }
        catch (InvalidOperationException) { }   // the window was closed
    }

    void ShowProgress(string text, double value)
    {
        if (status.Text != text) status.Text = text;
        if ((int)(value * stroke.Width) == (int)(progress * stroke.Width)) return;
        progress = value;
        Invalidate(Stroke);
    }

    void ShowNotes(Manifest manifest)
    {
        heading.Text = manifest.title ?? "What's new";   // no title before version 7
        version.Text = "Version " + manifest.version;
        notes.Text = (manifest.notes ?? "").Replace("\r", "");
    }

    void Finish(Manifest manifest, string problem, bool repaired)
    {
        if (updater.LauncherReplaced) { Close(); return; }   // Main starts the new one
        Manifest playable = problem == null ? manifest : updater.Installed();
        canPlay = playable != null;
        if (canPlay) ShowNotes(playable);
        ShowProgress(problem == null ? (repaired ? "Every game file is checked and correct" : "Up to date")
            : canPlay ? problem + "\nYou can still play version " + playable.version + ", online with friends who have it."
            : problem, problem == null ? 1 : 0);
        action.Text = canPlay ? "Play" : "Retry";
        action.Enabled = true;
        repair.Links[0].Enabled = true;
        action.Focus();
        if (problem == null && !File.Exists(shortcutAsked)) OfferShortcut();
    }

    // Asked once, whatever the answer.
    void OfferShortcut()
    {
        try
        {
            File.WriteAllText(shortcutAsked, "");
            if (MessageBox.Show(this, "Put Elemental Arena on your desktop?", "Elemental Arena", MessageBoxButtons.YesNo) == DialogResult.Yes)
                DesktopFiles.AddShortcut(Application.ExecutablePath, updater.Root, desktop);
        }
        catch (Exception error) { status.Text = "Couldn't make the shortcut: " + error.Message; }
    }

    void SaveReport()
    {
        try
        {
            string path = DesktopFiles.SaveReport(logs, desktop, updater.Installed());
            status.Text = "Report saved on your desktop, ready to send.";
            Process.Start("explorer.exe", "/select,\"" + path + "\"").Dispose();
        }
        catch (Exception error) { status.Text = "Couldn't save the report: " + error.Message; }
    }

    void Play()
    {
        try
        {
            Process.Start(new ProcessStartInfo(updater.GamePath) { WorkingDirectory = Path.GetDirectoryName(updater.GamePath), UseShellExecute = false });
            Close();
        }
        catch (System.ComponentModel.Win32Exception error) { status.Text = "Couldn't start the game: " + error.Message; }
    }

    public static string Explain(Exception error)
    {
        WebException web = error as WebException;
        if (web == null) return error.Message;
        HttpWebResponse response = web.Response as HttpWebResponse;
        if (response != null && response.StatusCode == HttpStatusCode.NotFound) return "No version to download yet. Ask whoever sent you this.";
        return "Couldn't reach the download server. Check your internet.";
    }
}
