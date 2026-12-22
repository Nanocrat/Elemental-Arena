using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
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

    // Test options: --feed <folder url>  --dir <install folder>  --headless (update, no window, exit code)
    [STAThread]
    static int Main(string[] args)
    {
        string feed = null;
        string root = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ElementalArena");
        bool headless = false;
        for (int i = 0; i < args.Length; i++)
        {
            if (args[i] == "--feed" && i + 1 < args.Length) feed = args[++i];
            else if (args[i] == "--dir" && i + 1 < args.Length) root = args[++i];
            else if (args[i] == "--headless") headless = true;
        }
        if (headless)
        {
            try { new Updater(root, feed).Update(); return 0; }
            catch (Exception error) { Console.Error.WriteLine(LauncherWindow.Explain(error)); return 1; }
        }
        bool first;
        using (new Mutex(true, "ElementalArenaLauncher", out first))
        {
            if (!first) return 0;   // already open; two would write the same files
            SetProcessDPIAware();
            Application.EnableVisualStyles();
            Application.Run(new LauncherWindow(new Updater(root, feed)));
        }
        return 0;
    }
}

class LauncherWindow : Form
{
    static readonly Color Ink = Color.FromArgb(14, 17, 24), Pale = Color.FromArgb(240, 240, 245),
        Dim = Color.FromArgb(176, 182, 198), Crimson = Color.FromArgb(219, 41, 51);

    readonly Updater updater;
    readonly Image art;
    readonly PrivateFontCollection fonts = new PrivateFontCollection();
    readonly float scale;
    readonly Label heading, status;
    readonly TextBox notes;
    readonly Button action;
    double progress;
    bool canPlay;

    public LauncherWindow(Updater gameUpdater)
    {
        updater = gameUpdater;
        using (Graphics screen = CreateGraphics()) scale = screen.DpiX / 96f;
        AutoScaleMode = AutoScaleMode.None;
        Text = "Elemental Arena";
        Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        ClientSize = new Size(Px(960), Px(540));
        FormBorderStyle = FormBorderStyle.FixedSingle;
        MaximizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        BackColor = Ink;
        DoubleBuffered = true;
        art = Image.FromStream(Assembly.GetExecutingAssembly().GetManifestResourceStream("art.jpg"));
        LoadTitleFont();

        heading = new Label { Bounds = Box(48, 206, 380, 26), ForeColor = Pale, BackColor = Color.Transparent, Font = Ui(12, FontStyle.Bold) };
        notes = new TextBox { Bounds = Box(48, 238, 380, 150), ForeColor = Dim, BackColor = Ink, Font = Ui(10.5f, FontStyle.Regular),
            BorderStyle = BorderStyle.None, Multiline = true, ReadOnly = true, TabStop = false, AccessibleName = "What's new" };
        status = new Label { Bounds = Box(48, 424, 640, 42), ForeColor = Pale, BackColor = Color.Transparent, Font = Ui(10, FontStyle.Regular),
            TextAlign = ContentAlignment.BottomLeft };
        action = new Button { Bounds = Box(732, 446, 180, 58), FlatStyle = FlatStyle.Flat, ForeColor = Color.White, BackColor = Crimson, Font = Ui(15, FontStyle.Bold) };
        action.FlatAppearance.BorderSize = 0;
        action.Click += delegate { if (canPlay) Play(); else StartUpdate(); };
        Controls.AddRange(new Control[] { heading, notes, status, action });
        AcceptButton = action;
        Shown += delegate { StartUpdate(); };
    }

    int Px(float value) { return (int)Math.Round(value * scale); }
    Rectangle Box(int x, int y, int w, int h) { return new Rectangle(Px(x), Px(y), Px(w), Px(h)); }
    static Font Ui(float points, FontStyle style) { return new Font("Segoe UI", points, style); }

    void LoadTitleFont()
    {
        using (Stream stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("title.ttf"))
        {
            byte[] data = new BinaryReader(stream).ReadBytes((int)stream.Length);
            IntPtr memory = Marshal.AllocCoTaskMem(data.Length);   // must outlive the collection
            Marshal.Copy(data, 0, memory, data.Length);
            fonts.AddMemoryFont(memory, data.Length);
        }
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
        g.TextRenderingHint = TextRenderingHint.AntiAlias;
        g.DrawImage(art, ClientRectangle);
        using (Font title = new Font(fonts.Families[0], 46 * scale, FontStyle.Regular, GraphicsUnit.Pixel))
        using (Brush brush = new SolidBrush(Pale))
        {
            g.DrawString("ELEMENTAL", title, brush, Px(40), Px(50));
            g.DrawString("ARENA", title, brush, Px(40), Px(104));
        }
        Rectangle bar = Box(48, 482, 640, 8);
        using (Brush back = new SolidBrush(Color.FromArgb(70, 255, 255, 255))) g.FillRectangle(back, bar);
        using (Brush fill = new SolidBrush(Crimson)) g.FillRectangle(fill, bar.X, bar.Y, (int)(bar.Width * progress), bar.Height);
    }

    void StartUpdate()
    {
        canPlay = false;
        action.Enabled = false;
        action.BackColor = Color.FromArgb(150, 155, 168);   // Windows draws disabled text dark
        action.Text = "PLAY";
        updater.Progress = delegate(string text, double value) { OnWindow(delegate { ShowProgress(text, value); }); };
        Thread worker = new Thread(delegate()
        {
            Manifest manifest = null;
            string problem = null;
            try { manifest = updater.Update(); }
            catch (Exception error) { problem = Explain(error); }
            OnWindow(delegate { Finish(manifest, problem); });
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
        if ((int)(value * 640) == (int)(progress * 640)) return;
        progress = value;
        Invalidate(Box(48, 482, 640, 8));
    }

    void Finish(Manifest manifest, string problem)
    {
        Manifest playable = problem == null ? manifest : updater.Installed();
        canPlay = playable != null;
        if (canPlay)
        {
            heading.Text = "What's new in version " + playable.version;
            notes.Text = (playable.notes ?? "").Replace("\r", "").Replace("\n", "\r\n");
        }
        ShowProgress(problem == null ? "Up to date"
            : canPlay ? problem + "\nYou can still play version " + playable.version + ", online only with friends on that version."
            : problem, problem == null ? 1 : 0);
        action.Text = canPlay ? "PLAY" : "RETRY";
        action.BackColor = Crimson;
        action.Enabled = true;
        action.Focus();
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
