using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows.Forms;

// The game's brush-and-ink look (scripts/ui/ink_kit.gd): its colours, its two fonts, and pictures from art/.
static class Ink
{
    public static readonly Color Black = Color.FromArgb(0x14, 0x17, 0x1a), Soft = Color.FromArgb(0x46, 0x4a, 0x4d), Paper = Color.FromArgb(0xfd, 0xfe, 0xfd),
        Ground = Color.FromArgb(0xfb, 0xfa, 0xf6), Seal = Color.FromArgb(0xb3, 0x20, 0x2a), Wash = Color.FromArgb(0xae, 0xb8, 0xb8);

    static readonly PrivateFontCollection brush = LoadFont("brush.ttf"), pen = LoadFont("pen.ttf");

    public static Font Brush(float pixels) { return new Font(brush.Families[0], pixels, FontStyle.Regular, GraphicsUnit.Pixel); }
    public static Font Pen(float pixels) { return new Font(pen.Families[0], pixels, FontStyle.Regular, GraphicsUnit.Pixel); }

    static PrivateFontCollection LoadFont(string name)
    {
        PrivateFontCollection fonts = new PrivateFontCollection();
        using (Stream stream = Open(name))
        {
            byte[] data = new BinaryReader(stream).ReadBytes((int)stream.Length);
            IntPtr memory = Marshal.AllocCoTaskMem(data.Length);   // must outlive the collection
            Marshal.Copy(data, 0, memory, data.Length);
            fonts.AddMemoryFont(memory, data.Length);
        }
        return fonts;
    }

    public static Bitmap Picture(string name, Size size)
    {
        Bitmap scaled = new Bitmap(size.Width, size.Height, PixelFormat.Format32bppPArgb);
        using (Image image = Image.FromStream(Open(name)))
        using (Graphics g = Graphics.FromImage(scaled))
        using (ImageAttributes edges = new ImageAttributes())
        {
            edges.SetWrapMode(WrapMode.TileFlipXY);   // no dark line along the borders
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
            g.DrawImage(image, new Rectangle(Point.Empty, size), 0, 0, image.Width, image.Height, GraphicsUnit.Pixel, edges);
        }
        return scaled;
    }

    static Stream Open(string name) { return Assembly.GetExecutingAssembly().GetManifestResourceStream(name); }
}

// Windows gives lettering coloured edges, which show on paper.
class InkLabel : Label
{
    protected override void OnPaint(PaintEventArgs e) { e.Graphics.TextRenderingHint = TextRenderingHint.AntiAlias; base.OnPaint(e); }
}

class InkLink : LinkLabel
{
    protected override void OnPaint(PaintEventArgs e) { e.Graphics.TextRenderingHint = TextRenderingHint.AntiAlias; base.OnPaint(e); }
}

// The red seal: lifted under the mouse or the keyboard, pale while there is nothing to press.
class SealButton : Button
{
    readonly Image behind, plain, lit, off;
    bool over;

    // `scene` is the window's picture; the seal is stamped on the part of it that `place` covers.
    public SealButton(Bitmap scene, Rectangle place)
    {
        Bounds = place;
        behind = scene.Clone(place, scene.PixelFormat);
        plain = Ink.Picture("play.png", place.Size);
        lit = Ink.Picture("play_lit.png", place.Size);
        off = Ink.Picture("play_off.png", place.Size);
        Cursor = Cursors.Hand;
    }

    protected override void OnMouseEnter(EventArgs e) { over = true; base.OnMouseEnter(e); Invalidate(); }
    protected override void OnMouseLeave(EventArgs e) { over = false; base.OnMouseLeave(e); Invalidate(); }

    protected override void OnPaint(PaintEventArgs e)
    {
        Graphics g = e.Graphics;
        g.DrawImageUnscaled(behind, 0, 0);
        g.DrawImageUnscaled(!Enabled ? off : over || (Focused && ShowFocusCues) ? lit : plain, 0, 0);
        g.TextRenderingHint = TextRenderingHint.AntiAlias;
        using (StringFormat middle = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
        using (Brush paper = new SolidBrush(Ink.Paper))
            g.DrawString(Text, Font, paper, ClientRectangle, middle);
    }
}

// What's new, one paragraph per line. Longer than the sheet: scrolls with the wheel, the arrow keys or its bar.
class NotesView : Control
{
    float offset, length;

    public NotesView()
    {
        SetStyle(ControlStyles.OptimizedDoubleBuffer | ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.Selectable, true);
        BackColor = Ink.Ground;
        ForeColor = Ink.Black;
        AccessibleRole = AccessibleRole.StaticText;
        TabStop = false;
    }

    int BarWidth { get { return Math.Max(4, Width / 60); } }
    bool Scrolls { get { return length > Height; } }

    protected override void OnTextChanged(EventArgs e)
    {
        base.OnTextChanged(e);
        AccessibleName = "What's new: " + Text;
        using (Graphics g = CreateGraphics()) length = Write(g, false);
        TabStop = Scrolls;
        ScrollTo(0);
    }

    // Draws or only measures the text; returns its height.
    float Write(Graphics g, bool draw)
    {
        g.TextRenderingHint = TextRenderingHint.AntiAlias;
        float y = 0;
        using (Brush ink = new SolidBrush(ForeColor))
            foreach (string line in Text.Split('\n'))
            {
                SizeF size = g.MeasureString(line, Font, Width - BarWidth * 3);
                if (draw) g.DrawString(line, Font, ink, new RectangleF(0, y - offset, Width - BarWidth * 3, size.Height + 1));
                y += size.Height + Font.Size * 0.3f;
            }
        return y;
    }

    void ScrollTo(float place)
    {
        offset = Math.Max(0, Math.Min(place, length - Height));
        Invalidate();
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        Write(e.Graphics, true);
        if (!Scrolls) return;
        using (Brush track = new SolidBrush(Color.FromArgb(90, Ink.Wash))) e.Graphics.FillRectangle(track, Width - BarWidth, 0, BarWidth, Height);
        using (Brush thumb = new SolidBrush(Focused ? Ink.Seal : Ink.Black))
            e.Graphics.FillRectangle(thumb, Width - BarWidth, offset / length * Height, BarWidth, Height * Height / length);
    }

    protected override void OnMouseWheel(MouseEventArgs e) { ScrollTo(offset - e.Delta / 120f * Font.Height * 2); }
    protected override void OnMouseDown(MouseEventArgs e) { if (Scrolls) { Focus(); Drag(e); } }
    protected override void OnMouseMove(MouseEventArgs e) { if (e.Button == MouseButtons.Left) Drag(e); }
    protected override void OnGotFocus(EventArgs e) { base.OnGotFocus(e); Invalidate(); }
    protected override void OnLostFocus(EventArgs e) { base.OnLostFocus(e); Invalidate(); }
    protected override bool IsInputKey(Keys key) { return key == Keys.Up || key == Keys.Down || base.IsInputKey(key); }
    protected override void OnKeyDown(KeyEventArgs e)
    {
        base.OnKeyDown(e);
        if (e.KeyCode == Keys.Down) ScrollTo(offset + Font.Height);
        if (e.KeyCode == Keys.Up) ScrollTo(offset - Font.Height);
    }

    void Drag(MouseEventArgs e) { if (e.X > Width - BarWidth * 3) ScrollTo((float)e.Y / Height * length - Height / 2f); }
}
