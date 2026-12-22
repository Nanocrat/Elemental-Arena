using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

// The published version: its files, and what's new. Written by make_feed.py.
public class Manifest
{
    public string version;
    public string notes;
    public List<GameFile> files;
}

public class GameFile
{
    public string name;
    public long size;
    public string sha256;
    public long download_size;
}

// Installs and updates the game under `root`:
//   game/           the playable files        installed.json  their manifest
//   staging/        verified downloads; once staging/manifest.json exists they are complete
//                   and get moved into game/ (an interrupted move is finished on the next start).
public class Updater
{
    public const string GameExe = "ElementalArena.exe";
    const string Releases = "https://github.com/Nanocrat/Elemental-Arena/releases";

    readonly string feed;   // tests: a folder URL; null = GitHub releases
    readonly string gameDir, stagingDir, installedPath, stagedPath;

    public Action<string, double> Progress = delegate { };

    public Updater(string root, string feedUrl)
    {
        feed = feedUrl;
        gameDir = Path.Combine(root, "game");
        stagingDir = Path.Combine(root, "staging");
        installedPath = Path.Combine(root, "installed.json");
        stagedPath = Path.Combine(stagingDir, "manifest.json");
        Directory.CreateDirectory(gameDir);
        ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
    }

    public string GamePath { get { return Path.Combine(gameDir, GameExe); } }

    // The installed version, or null when there is nothing complete to play.
    public Manifest Installed()
    {
        if (!File.Exists(installedPath) || File.Exists(stagedPath)) return null;
        try
        {
            Manifest manifest = Parse(File.ReadAllText(installedPath));
            foreach (GameFile file in manifest.files)
            {
                FileInfo info = new FileInfo(Path.Combine(gameDir, file.name));
                if (!info.Exists || info.Length != file.size) return null;
            }
            return manifest;
        }
        catch (InvalidDataException) { return null; }
    }

    public Manifest Update()
    {
        Progress("Checking for updates", 0);
        if (File.Exists(stagedPath)) Apply();
        string text = FetchText((feed ?? Releases + "/latest/download") + "/manifest.json");
        Manifest latest = Parse(text);
        string source = feed ?? Releases + "/download/v" + latest.version;

        List<GameFile> needed = new List<GameFile>();
        long total = 0, done = 0;
        Manifest installed = Installed();
        foreach (GameFile file in latest.files)
        {
            if (IsCurrent(file, installed)) continue;
            needed.Add(file);
            total += file.download_size;
        }
        if (needed.Count == 0 && installed != null && installed.version == latest.version) return latest;

        Directory.CreateDirectory(stagingDir);
        foreach (GameFile file in needed)
        {
            string staged = Path.Combine(stagingDir, file.name);
            // A file finished before an interrupted download is kept.
            if (!Matches(staged, file)) Download(source + "/" + file.name + ".gz", staged, file, done, total);
            done += file.download_size;
        }
        Progress("Installing", 1);
        string partial = stagedPath + ".tmp";
        File.WriteAllText(partial, text);
        File.Move(partial, stagedPath);
        Apply();
        return latest;
    }

    void Apply()
    {
        Manifest staged = Parse(File.ReadAllText(stagedPath));
        foreach (GameFile file in staged.files) RequireUnlocked(Path.Combine(gameDir, file.name));
        foreach (GameFile file in staged.files)
        {
            string from = Path.Combine(stagingDir, file.name), to = Path.Combine(gameDir, file.name);
            if (!File.Exists(from)) continue;
            File.Delete(to);
            File.Move(from, to);
        }
        File.Copy(stagedPath, installedPath, true);
        File.Delete(stagedPath);
        Directory.Delete(stagingDir, true);
    }

    static void RequireUnlocked(string path)
    {
        if (!File.Exists(path)) return;
        try { using (File.Open(path, FileMode.Open, FileAccess.ReadWrite, FileShare.None)) { } }
        catch (IOException) { throw new IOException("Elemental Arena is still running. Close it, then press Retry."); }
    }

    bool IsCurrent(GameFile file, Manifest installed)
    {
        if (installed != null)
            foreach (GameFile old in installed.files)
                if (old.name == file.name) return Same(old.sha256, file.sha256);
        return Matches(Path.Combine(gameDir, file.name), file);
    }

    static bool Matches(string path, GameFile file)
    {
        if (!File.Exists(path) || new FileInfo(path).Length != file.size) return false;
        using (SHA256 sha = new SHA256CryptoServiceProvider())
        using (Stream stream = File.OpenRead(path))
            return Same(Hex(sha.ComputeHash(stream)), file.sha256);
    }

    void Download(string url, string path, GameFile file, long doneBefore, long total)
    {
        long written = 0;
        using (WebResponse response = Request(url).GetResponse())
        using (CountingStream body = new CountingStream(response.GetResponseStream()))
        using (GZipStream unpacked = new GZipStream(body, CompressionMode.Decompress))
        using (FileStream output = File.Create(path))
        {
            byte[] buffer = new byte[1 << 17];
            int read;
            while ((read = unpacked.Read(buffer, 0, buffer.Length)) > 0)
            {
                written += read;
                if (written > file.size) break;
                output.Write(buffer, 0, read);
                long got = doneBefore + body.Count;
                Progress(string.Format("Downloading {0} of {1} MB", got >> 20, Math.Max(1, total >> 20)), Math.Min(1.0, got / (double)Math.Max(1, total)));
            }
        }
        if (!Matches(path, file))
        {
            File.Delete(path);
            throw new InvalidDataException("The download was damaged. Press Retry.");
        }
    }

    static HttpWebRequest Request(string url)
    {
        HttpWebRequest request = (HttpWebRequest)WebRequest.Create(url);
        request.UserAgent = "ElementalArenaLauncher";
        request.Timeout = 15000;
        request.ReadWriteTimeout = 30000;
        return request;
    }

    static string FetchText(string url)
    {
        using (WebResponse response = Request(url).GetResponse())
        using (StreamReader reader = new StreamReader(response.GetResponseStream()))
            return reader.ReadToEnd();
    }

    // The manifest comes from the network: names must be plain file names, so nothing is written outside game/.
    static Manifest Parse(string text)
    {
        Manifest manifest = null;
        try { manifest = new JavaScriptSerializer().Deserialize<Manifest>(text); }
        catch (ArgumentException) { }
        catch (InvalidOperationException) { }
        bool ok = manifest != null && manifest.files != null && Regex.IsMatch(manifest.version ?? "", @"\A[0-9]{1,9}\z");
        bool hasExe = false;
        if (ok)
            foreach (GameFile file in manifest.files)
            {
                ok &= file != null && file.size > 0 && Regex.IsMatch(file.name ?? "", @"\A[A-Za-z0-9_]+\.(exe|pck|txt)\z")
                    && Regex.IsMatch(file.sha256 ?? "", @"\A[0-9a-fA-F]{64}\z");
                hasExe |= file != null && file.name == GameExe;
            }
        if (!ok || !hasExe) throw new InvalidDataException("The update information couldn't be read.");
        return manifest;
    }

    static bool Same(string a, string b) { return string.Equals(a, b, StringComparison.OrdinalIgnoreCase); }
    static string Hex(byte[] bytes) { return BitConverter.ToString(bytes).Replace("-", ""); }
}

// Counts the compressed bytes read, for the progress bar.
class CountingStream : Stream
{
    readonly Stream inner;
    public long Count;
    public CountingStream(Stream stream) { inner = stream; }
    public override int Read(byte[] buffer, int offset, int count)
    {
        int read = inner.Read(buffer, offset, count);
        Count += read;
        return read;
    }
    protected override void Dispose(bool disposing) { if (disposing) inner.Dispose(); base.Dispose(disposing); }
    public override bool CanRead { get { return true; } }
    public override bool CanSeek { get { return false; } }
    public override bool CanWrite { get { return false; } }
    public override long Length { get { throw new NotSupportedException(); } }
    public override long Position { get { throw new NotSupportedException(); } set { throw new NotSupportedException(); } }
    public override void Flush() { }
    public override long Seek(long offset, SeekOrigin origin) { throw new NotSupportedException(); }
    public override void SetLength(long value) { throw new NotSupportedException(); }
    public override void Write(byte[] buffer, int offset, int count) { throw new NotSupportedException(); }
}
