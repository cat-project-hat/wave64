// wave64 launcher - a one-window front end for the AMD profile.
//
// Built with the C# compiler that ships with Windows (csc.exe) against the
// in-box WinForms assemblies, so it needs no SDK to build and no runtime to
// install: .NET Framework 4.x is part of Windows 10 and 11. See build.ps1.
//
// It shells out to profile\launch-wave64.ps1 rather than reimplementing it.
// The script stays the single source of truth for every setting; this window
// shows state and runs it.

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Management;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace Wave64
{
    static class Palette
    {
        public static readonly Color Ground  = ColorTranslator.FromHtml("#0E0E0E");
        public static readonly Color Tile    = ColorTranslator.FromHtml("#171717");
        public static readonly Color TileHot = ColorTranslator.FromHtml("#1F1F1F");
        public static readonly Color Rule    = ColorTranslator.FromHtml("#2A2A2A");
        public static readonly Color Ink     = ColorTranslator.FromHtml("#F2F2F2");
        public static readonly Color Dim     = ColorTranslator.FromHtml("#8D8D8D");
        public static readonly Color Faint   = ColorTranslator.FromHtml("#5E5E5E");
        public static readonly Color Amd     = ColorTranslator.FromHtml("#ED1C24");
        public static readonly Color AmdDeep = ColorTranslator.FromHtml("#7A0D12");
        public static readonly Color Ok      = ColorTranslator.FromHtml("#4EC16F");
        public static readonly Color Warn    = ColorTranslator.FromHtml("#E8A33D");
    }

    // Where everything lives, resolved once. Nothing is hardcoded to one PC.
    class Paths
    {
        public string ExeDir;      // folder holding wave64.exe
        public string Profile;     // profile\launch-wave64.ps1
        public string PageFile;    // profile\configure-pagefile.ps1
        public string Cache;       // runtime cache
        public string Logs;        // profile\logs
        public string Runtime;     // ScarlettPort checkout, or null

        public static Paths Resolve()
        {
            var l = new Paths();
            l.ExeDir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            // The exe may sit at the repo root or inside launcher\.
            foreach (var root in new[] { l.ExeDir, Directory.GetParent(l.ExeDir) == null ? null : Directory.GetParent(l.ExeDir).FullName })
            {
                if (root == null) continue;
                var p = Path.Combine(root, "profile", "launch-wave64.ps1");
                if (File.Exists(p))
                {
                    l.Profile  = p;
                    l.PageFile = Path.Combine(root, "profile", "configure-pagefile.ps1");
                    l.Logs     = Path.Combine(root, "profile", "logs");
                    break;
                }
            }
            var env = Environment.GetEnvironmentVariable("SCARLETT_CACHE_DIR");
            l.Cache = string.IsNullOrEmpty(env) ? @"C:\scarlett-cache" : env;

            var dir = Environment.GetEnvironmentVariable("SCARLETT_DIR");
            if (!string.IsNullOrEmpty(dir) && HasRuntime(dir)) l.Runtime = dir;
            if (l.Runtime == null && l.Profile != null)
            {
                var repo = Directory.GetParent(Path.GetDirectoryName(l.Profile)).FullName;
                foreach (var c in new[] { repo, Path.Combine(Directory.GetParent(repo).FullName, "ScarlettPort") })
                    if (HasRuntime(c)) { l.Runtime = c; break; }
            }
            return l;
        }

        static bool HasRuntime(string dir)
        {
            try { return File.Exists(Path.Combine(dir, @"engine\target\release\scarlett.exe")); }
            catch { return false; }
        }
    }

    // What the window reports. Read live, never assumed.
    class Status
    {
        public long RamMb, CommitLimitMb, FreeCommitMb, CardMb, CacheFreeMb;
        public int PipelinesBuilt, PipelinesRefused;
        public bool RuntimeFound, ProfileFound;

        // Upstream asks for RAM plus page file to reach 52 GB. The peak measured
        // on the reference machine was 40,750 MB with a 4,096 MB compile floor.
        public const long CommitWanted = 52L * 1024;

        public static Status Read(Paths l)
        {
            var s = new Status();
            s.ProfileFound = l.Profile != null && File.Exists(l.Profile);
            s.RuntimeFound = l.Runtime != null;
            try
            {
                using (var q = new ManagementObjectSearcher(
                    "SELECT TotalVisibleMemorySize, TotalVirtualMemorySize, FreeVirtualMemory FROM Win32_OperatingSystem"))
                    foreach (ManagementObject o in q.Get())
                    {
                        s.RamMb         = Convert.ToInt64(o["TotalVisibleMemorySize"]) / 1024;
                        s.CommitLimitMb = Convert.ToInt64(o["TotalVirtualMemorySize"]) / 1024;
                        s.FreeCommitMb  = Convert.ToInt64(o["FreeVirtualMemory"]) / 1024;
                    }
            }
            catch { }

            s.CardMb = CardMemoryMb();

            try
            {
                var drive = Path.GetPathRoot(l.Cache);
                if (!string.IsNullOrEmpty(drive))
                    s.CacheFreeMb = new DriveInfo(drive).AvailableFreeSpace / (1024 * 1024);
            }
            catch { }

            s.PipelinesBuilt   = CountLines(Path.Combine(l.Cache, @"pipelines\warm-done.txt"));
            s.PipelinesRefused = CountLines(Path.Combine(l.Cache, @"pipelines\warm-bad.txt"));
            return s;
        }

        // Win32_VideoController.AdapterRAM is a signed 32-bit field and saturates
        // at 4095 MB, so a 16 GB card reads as 4 GB. The real figure is
        // qwMemorySize under the display-class key.
        static long CardMemoryMb()
        {
            long best = 0;
            try
            {
                using (var cls = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(
                    @"SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}"))
                {
                    if (cls != null)
                        foreach (var name in cls.GetSubKeyNames())
                        {
                            try
                            {
                                using (var k = cls.OpenSubKey(name))
                                {
                                    if (k == null) continue;
                                    var v = k.GetValue("HardwareInformation.qwMemorySize");
                                    if (v == null) continue;
                                    long bytes = Convert.ToInt64(v);
                                    long mb = bytes / (1024 * 1024);
                                    if (mb > best) best = mb;
                                }
                            }
                            catch { }   // \Properties denies access; skip it
                        }
                }
            }
            catch { }
            return best;
        }

        static int CountLines(string path)
        {
            try
            {
                if (!File.Exists(path)) return 0;
                int n = 0;
                using (var r = new StreamReader(path))
                    while (r.ReadLine() != null) n++;
                return n;
            }
            catch { return 0; }
        }
    }

    // A flat tile: label, big value, one line underneath, optional meter.
    class Tile : Control
    {
        public string Label = "", Value = "", Note = "";
        public Color ValueColor = Palette.Ink;
        public double Meter = -1;            // 0..1, or below 0 for none
        public Color MeterColor = Palette.Amd;

        public Tile()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            BackColor = Palette.Tile;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
            using (var b = new SolidBrush(Palette.Tile))
            using (var path = Round(new Rectangle(0, 0, Width - 1, Height - 1), 10))
                g.FillPath(b, path);

            using (var f = new Font("Segoe UI", 7.5f, FontStyle.Bold))
            using (var b = new SolidBrush(Palette.Faint))
                g.DrawString(Label.ToUpperInvariant(), f, b, 16, 14);

            using (var f = new Font("Segoe UI Semibold", 21f))
            using (var b = new SolidBrush(ValueColor))
                g.DrawString(Value, f, b, 13, 32);

            if (Meter >= 0)
            {
                var track = new Rectangle(16, Height - 34, Width - 32, 6);
                using (var b = new SolidBrush(Color.FromArgb(255, 10, 10, 10)))
                using (var p = Round(track, 3)) g.FillPath(b, p);
                int w = (int)Math.Round(track.Width * Math.Min(1.0, Math.Max(0.0, Meter)));
                if (w > 3)
                    using (var b = new SolidBrush(MeterColor))
                    using (var p = Round(new Rectangle(track.X, track.Y, w, track.Height), 3))
                        g.FillPath(b, p);
            }

            if (!string.IsNullOrEmpty(Note))
                using (var f = new Font("Segoe UI", 8.25f))
                using (var b = new SolidBrush(Palette.Dim))
                    g.DrawString(Note, f, b,
                        new RectangleF(16, Meter >= 0 ? Height - 26 : Height - 40, Width - 32, 34));
        }

        internal static GraphicsPath Round(Rectangle r, int radius)
        {
            var p = new GraphicsPath();
            int d = radius * 2;
            if (d <= 0 || r.Width <= d || r.Height <= d) { p.AddRectangle(r); return p; }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }
    }

    // A flat button. Primary carries the accent; the rest stay quiet.
    class Blade : Control
    {
        public bool Primary;
        bool hot, down;

        public Blade()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            Cursor = Cursors.Hand;
            Height = 44;
        }

        protected override void OnMouseEnter(EventArgs e) { hot = true;  Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hot = false; down = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { down = true;  Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e)   { down = false; Invalidate(); base.OnMouseUp(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
            var r = new Rectangle(0, 0, Width - 1, Height - 1);
            Color fill = Primary
                ? (down ? Palette.AmdDeep : hot ? Color.FromArgb(255, 255, 45, 52) : Palette.Amd)
                : (down ? Palette.Tile : hot ? Palette.TileHot : Palette.Tile);
            using (var b = new SolidBrush(Enabled ? fill : Palette.Tile))
            using (var p = Tile.Round(r, 8)) g.FillPath(b, p);
            if (!Primary)
                using (var pen = new Pen(Palette.Rule))
                using (var p = Tile.Round(r, 8)) g.DrawPath(pen, p);

            var ink = !Enabled ? Palette.Faint : Primary ? Color.White : Palette.Ink;
            using (var f = new Font("Segoe UI Semibold", 9.75f))
            using (var b = new SolidBrush(ink))
            using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center })
                g.DrawString(Text, f, b, r, sf);

            if (Focused && Enabled)
                using (var pen = new Pen(Palette.Amd, 2))
                    g.DrawPath(pen, Tile.Round(Rectangle.Inflate(r, -2, -2), 7));
        }

        protected override bool IsInputKey(Keys k) { return k == Keys.Enter || k == Keys.Space || base.IsInputKey(k); }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Enter || e.KeyCode == Keys.Space) InvokeOnClick(this, EventArgs.Empty);
            base.OnKeyDown(e);
        }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
    }

    class Shell : Form
    {
        readonly Paths layout = Paths.Resolve();
        Status status;
        readonly Tile tCommit = new Tile(), tCard = new Tile(), tPipes = new Tile(), tCache = new Tile();
        readonly Blade bPlay = new Blade { Text = "Play", Primary = true },
                       bPreload = new Blade { Text = "Build pipelines" },
                       bPageFile = new Blade { Text = "Fix page file" },
                       bLogs = new Blade { Text = "Open logs" },
                       bRefresh = new Blade { Text = "Refresh" };
        readonly TextBox output = new TextBox();
        readonly Label hint = new Label();
        Process running;

        public Shell()
        {
            Text = "wave64";
            BackColor = Palette.Ground;
            ForeColor = Palette.Ink;
            Font = new Font("Segoe UI", 9f);
            ClientSize = new Size(960, 680);
            MinimumSize = new Size(760, 560);
            StartPosition = FormStartPosition.CenterScreen;
            DoubleBuffered = true;

            foreach (var t in new[] { tCommit, tCard, tPipes, tCache }) Controls.Add(t);

            hint.AutoSize = false;
            hint.ForeColor = Palette.Dim;
            hint.Font = new Font("Segoe UI", 8.25f);
            Controls.Add(hint);

            output.Multiline = true;
            output.ReadOnly = true;
            output.ScrollBars = ScrollBars.Vertical;
            output.BackColor = Color.FromArgb(255, 10, 10, 10);
            output.ForeColor = Palette.Dim;
            output.BorderStyle = BorderStyle.FixedSingle;
            output.Font = new Font("Consolas", 8.5f);
            output.WordWrap = false;
            Controls.Add(output);

            bPlay.Click     += (s, e) => Run("");
            bPreload.Click  += (s, e) => Run("-Preload -NoLaunch");
            bPageFile.Click += (s, e) => Elevate();
            bLogs.Click     += (s, e) => OpenLogs();
            bRefresh.Click  += (s, e) => Refresh2();
            foreach (var b in new[] { bPlay, bPreload, bPageFile, bLogs, bRefresh }) Controls.Add(b);

            Refresh2();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;

            // Mark: a circle crossed by two half-waves in opposite phase.
            int cx = 46, cy = 46, r = 20;
            using (var pen = new Pen(Palette.Amd, 2.4f))
                g.DrawEllipse(pen, cx - r, cy - r, r * 2, r * 2);
            using (var pen = new Pen(Palette.Amd, 3.6f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                g.DrawBeziers(pen, Wave(cx, cy, r, -1));
            using (var pen = new Pen(Palette.AmdDeep, 3.6f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                g.DrawBeziers(pen, Wave(cx, cy, r, 1));

            using (var f = new Font("Segoe UI Semibold", 17f))
            using (var b = new SolidBrush(Palette.Ink))
                g.DrawString("wave64", f, b, 76, 24);
            using (var f = new Font("Segoe UI", 8.25f))
            using (var b = new SolidBrush(Palette.Dim))
                g.DrawString("AMD profile for the ScarlettPort runtime", f, b, 78, 51);

            using (var pen = new Pen(Palette.Rule))
                g.DrawLine(pen, 24, 86, ClientSize.Width - 24, 86);
        }

        static PointF[] Wave(int cx, int cy, int r, int dir)
        {
            float x0 = cx - r * 1.15f, x1 = cx, x2 = cx + r * 1.15f;
            float amp = r * 0.62f * dir;
            return new[]
            {
                new PointF(x0, cy),
                new PointF(x0 + (x1 - x0) * 0.33f, cy - amp),
                new PointF(x0 + (x1 - x0) * 0.67f, cy - amp),
                new PointF(x1, cy),
                new PointF(x1 + (x2 - x1) * 0.33f, cy + amp),
                new PointF(x1 + (x2 - x1) * 0.67f, cy + amp),
                new PointF(x2, cy),
            };
        }

        protected override void OnResize(EventArgs e)
        {
            base.OnResize(e);
            int pad = 24, gap = 12;
            int w = ClientSize.Width - pad * 2;
            var tiles = new[] { tCommit, tCard, tPipes, tCache };
            int cols = w < 760 ? 2 : 4;
            int tw = (w - gap * (cols - 1)) / cols, th = 128;
            for (int i = 0; i < tiles.Length; i++)
            {
                tiles[i].SetBounds(pad + (i % cols) * (tw + gap),
                                   104 + (i / cols) * (th + gap), tw, th);
            }
            int rows = (int)Math.Ceiling(tiles.Length / (double)cols);
            int y = 104 + rows * (th + gap) + 4;

            var buttons = new[] { bPlay, bPreload, bPageFile, bLogs, bRefresh };
            int bw = (w - gap * (buttons.Length - 1)) / buttons.Length;
            for (int i = 0; i < buttons.Length; i++)
                buttons[i].SetBounds(pad + i * (bw + gap), y, bw, 44);
            y += 44 + 10;

            hint.SetBounds(pad, y, w, 20);
            y += 24;
            output.SetBounds(pad, y, w, Math.Max(80, ClientSize.Height - y - pad));
            Invalidate();
        }

        void Refresh2()
        {
            status = Status.Read(layout);

            bool commitOk = status.CommitLimitMb >= Status.CommitWanted;
            tCommit.Label = "Commit limit";
            tCommit.Value = status.CommitLimitMb > 0 ? status.CommitLimitMb.ToString("N0") + " MB" : "unknown";
            tCommit.Meter = status.CommitLimitMb <= 0 ? -1
                          : Math.Min(1.0, status.CommitLimitMb / (double)Status.CommitWanted);
            tCommit.MeterColor = commitOk ? Palette.Ok : Palette.Warn;
            tCommit.ValueColor = commitOk ? Palette.Ink : Palette.Warn;
            tCommit.Note = commitOk
                ? "RAM " + status.RamMb.ToString("N0") + " MB. Clears the 52 GB upstream asks for."
                : "Under 52 GB. This is what refuses pipeline compiles.";

            tCard.Label = "Card memory";
            tCard.Value = status.CardMb > 0 ? status.CardMb.ToString("N0") + " MB" : "unknown";
            tCard.Meter = -1;
            tCard.Note = status.CardMb > 0
                ? "Budget capped at 70%, about " + ((long)(status.CardMb * 0.70)).ToString("N0") + " MB."
                : "Could not read qwMemorySize; the profile leaves the budget to the system.";

            tPipes.Label = "Pipelines built";
            tPipes.Value = status.PipelinesBuilt.ToString("N0");
            tPipes.Meter = -1;
            tPipes.ValueColor = status.PipelinesBuilt > 0 ? Palette.Ok : Palette.Faint;
            tPipes.Note = status.PipelinesRefused > 0
                ? status.PipelinesRefused.ToString("N0") + " refused. See warm-bad.txt."
                : status.PipelinesBuilt > 0 ? "None refused." : "Nothing built yet. Use Build pipelines.";

            tCache.Label = "Cache disk free";
            tCache.Value = status.CacheFreeMb > 0 ? (status.CacheFreeMb / 1024).ToString("N0") + " GB" : "unknown";
            tCache.Meter = -1;
            tCache.Note = status.CacheFreeMb < 24576
                ? "Under 24 GB: the page pool stays on the Windows page file."
                : "Enough for the sparse page pool.";

            bool ready = status.ProfileFound && status.RuntimeFound;
            bPlay.Enabled = bPreload.Enabled = ready && running == null;
            if (!status.ProfileFound)
                hint.Text = "profile\\launch-wave64.ps1 not found next to this program.";
            else if (!status.RuntimeFound)
                hint.Text = "ScarlettPort not found. Set SCARLETT_DIR, or put this folder beside the checkout.";
            else if (running != null)
                hint.Text = "Running. Close the title to come back.";
            else
                hint.Text = "Runtime: " + layout.Runtime;
            Invalidate();
        }

        void Run(string args)
        {
            if (running != null || !status.ProfileFound) return;
            output.Clear();
            var psi = new ProcessStartInfo
            {
                FileName = "powershell.exe",
                Arguments = "-NoProfile -ExecutionPolicy Bypass -File \"" + layout.Profile + "\" " + args,
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                WorkingDirectory = Path.GetDirectoryName(layout.Profile),
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8,
            };
            if (layout.Runtime != null) psi.EnvironmentVariables["SCARLETT_DIR"] = layout.Runtime;

            var p = new Process { StartInfo = psi, EnableRaisingEvents = true };
            p.OutputDataReceived += (s, e) => Append(e.Data);
            p.ErrorDataReceived  += (s, e) => Append(e.Data);
            p.Exited += (s, e) => BeginInvoke((Action)(() =>
            {
                Append("--- exited with code " + p.ExitCode + " ---");
                running = null;
                Refresh2();
            }));
            try
            {
                p.Start();
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();
                running = p;
                Refresh2();
            }
            catch (Exception ex) { Append("could not start: " + ex.Message); }
        }

        void Append(string line)
        {
            if (line == null) return;
            if (output.InvokeRequired) { output.BeginInvoke((Action)(() => Append(line))); return; }
            output.AppendText(line + Environment.NewLine);
        }

        // The page file is a system setting, so this one step asks for elevation
        // and nothing else in this program does.
        void Elevate()
        {
            if (layout.PageFile == null || !File.Exists(layout.PageFile))
            {
                Append("configure-pagefile.ps1 not found.");
                return;
            }
            if (MessageBox.Show(
                    "This sets a fixed 48 GB page file on the cache drive and needs Administrator. " +
                    "A reboot is required afterwards.\r\n\r\nContinue?",
                    "wave64", MessageBoxButtons.OKCancel, MessageBoxIcon.Warning) != DialogResult.OK)
                return;
            try
            {
                Process.Start(new ProcessStartInfo
                {
                    FileName = "powershell.exe",
                    Arguments = "-NoProfile -ExecutionPolicy Bypass -NoExit -File \"" + layout.PageFile + "\"",
                    UseShellExecute = true,
                    Verb = "runas",
                });
            }
            catch (Exception ex) { Append("elevation refused: " + ex.Message); }
        }

        void OpenLogs()
        {
            try
            {
                if (layout.Logs != null && !Directory.Exists(layout.Logs)) Directory.CreateDirectory(layout.Logs);
                if (layout.Logs != null) Process.Start("explorer.exe", "\"" + layout.Logs + "\"");
            }
            catch (Exception ex) { Append("could not open the logs folder: " + ex.Message); }
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (running != null && !running.HasExited)
            {
                if (MessageBox.Show("Something is still running. Close anyway?", "wave64",
                        MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
                { e.Cancel = true; return; }
            }
            base.OnFormClosing(e);
        }

        [STAThread]
        static void Main()
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new Shell());
        }
    }
}
