// wave64 launcher - a one-window front end for the AMD profile.
//
// Built with the C# compiler that ships with Windows (csc.exe) against the
// in-box WinForms assemblies, so it needs no SDK to build and no runtime to
// install: .NET Framework 4.x is part of Windows 10 and 11. See build.ps1.
//
// It shells out to profile\launch-wave64.ps1 rather than reimplementing it.
// The script stays the single source of truth for every setting; this window
// shows state and runs it.
//
// The layout follows the console-dashboard idiom: the tiles are the
// navigation, one large tile carries the primary action, selection is a ring
// that moves with focus, and the figures sit in a strip rather than competing
// with the actions.

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Management;
using System.Media;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace Wave64
{
    static class Palette
    {
        public static readonly Color Ground  = ColorTranslator.FromHtml("#0D0D0D");
        public static readonly Color Strip   = ColorTranslator.FromHtml("#141414");
        public static readonly Color Tile    = ColorTranslator.FromHtml("#1C1C1C");
        public static readonly Color TileHot = ColorTranslator.FromHtml("#272727");
        public static readonly Color Rule    = ColorTranslator.FromHtml("#2E2E2E");
        public static readonly Color Ink     = ColorTranslator.FromHtml("#F4F4F4");
        public static readonly Color Dim     = ColorTranslator.FromHtml("#9A9A9A");
        public static readonly Color Faint   = ColorTranslator.FromHtml("#616161");
        public static readonly Color Amd     = ColorTranslator.FromHtml("#ED1C24");
        public static readonly Color AmdDeep = ColorTranslator.FromHtml("#7A0D12");
        public static readonly Color Ok      = ColorTranslator.FromHtml("#4EC16F");
        public static readonly Color Warn    = ColorTranslator.FromHtml("#E8A33D");
    }

    static class Draw
    {
        public static GraphicsPath Round(Rectangle r, int radius)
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

        // The mark: a ring crossed by two half-waves in opposite phase.
        public static void Mark(Graphics g, float cx, float cy, float r, float stroke, float reach)
        {
            using (var pen = new Pen(Palette.Amd, stroke))
                g.DrawEllipse(pen, cx - r, cy - r, r * 2, r * 2);
            using (var pen = new Pen(Palette.Amd, stroke * 1.5f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                g.DrawBeziers(pen, Half(cx, cy, r, -1, reach));
            using (var pen = new Pen(Palette.AmdDeep, stroke * 1.5f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                g.DrawBeziers(pen, Half(cx, cy, r, 1, reach));
        }

        public static PointF[] Half(float cx, float cy, float r, int dir, float reach)
        {
            float amp = r * 0.62f * dir, x0 = cx - reach, x1 = cx, x2 = cx + reach;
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
    }

    // A short boot sound, synthesised rather than shipped: no binary asset in
    // the repository, and the code says exactly what it plays. A low sweep
    // under two rising notes, about 1.2 s, 44.1 kHz 16-bit mono.
    static class BootSound
    {
        public static void Play()
        {
            try
            {
                using (var ms = new MemoryStream(Render()))
                using (var p = new SoundPlayer(ms))
                    p.Play();                       // asynchronous; never blocks the boot screen
            }
            catch { }                               // no audio device, or audio is off: not an error
        }

        static byte[] Render()
        {
            const int rate = 44100;
            const double seconds = 1.25;
            int n = (int)(rate * seconds);
            var pcm = new short[n];

            for (int i = 0; i < n; i++)
            {
                double t = i / (double)rate;
                double v = 0;

                // A sweep from 55 to 110 Hz under everything, fading in and out.
                double sweep = 55 + 55 * Math.Min(1.0, t / 0.9);
                v += 0.22 * Math.Sin(2 * Math.PI * sweep * t) * Env(t, 0.00, 0.25, 1.25);

                // Two notes a fifth apart, the second entering late.
                v += 0.30 * Math.Sin(2 * Math.PI * 329.63 * t) * Env(t, 0.10, 0.06, 0.85);  // E4
                v += 0.26 * Math.Sin(2 * Math.PI * 493.88 * t) * Env(t, 0.38, 0.05, 0.80);  // B4

                // A quiet octave above, for air.
                v += 0.10 * Math.Sin(2 * Math.PI * 987.77 * t) * Env(t, 0.42, 0.04, 0.55);

                if (v > 1) v = 1; else if (v < -1) v = -1;
                pcm[i] = (short)(v * short.MaxValue * 0.80);
            }

            using (var ms = new MemoryStream())
            using (var w = new BinaryWriter(ms))
            {
                int bytes = n * 2;
                w.Write(Encoding.ASCII.GetBytes("RIFF"));
                w.Write(36 + bytes);
                w.Write(Encoding.ASCII.GetBytes("WAVEfmt "));
                w.Write(16);                 // PCM header size
                w.Write((short)1);           // PCM
                w.Write((short)1);           // mono
                w.Write(rate);
                w.Write(rate * 2);           // byte rate
                w.Write((short)2);           // block align
                w.Write((short)16);          // bits
                w.Write(Encoding.ASCII.GetBytes("data"));
                w.Write(bytes);
                foreach (var s in pcm) w.Write(s);
                w.Flush();
                return ms.ToArray();
            }
        }

        // Attack then exponential decay, zero before `start`.
        static double Env(double t, double start, double attack, double length)
        {
            double u = t - start;
            if (u < 0 || u > length) return 0;
            double a = attack <= 0 ? 1 : Math.Min(1, u / attack);
            return a * Math.Exp(-3.2 * u / length);
        }
    }

    // Where everything lives, resolved once. Nothing is hardcoded to one PC.
    class Paths
    {
        public string ExeDir, Profile, PageFile, Cache, Logs, Runtime, Game;

        public const string TitleExe = "game_scarlett_master.exe";

        public static bool HasTitle(string dir)
        {
            try { return !string.IsNullOrEmpty(dir) && File.Exists(Path.Combine(dir, TitleExe)); }
            catch { return false; }
        }

        static bool HasRuntime(string dir)
        {
            return RuntimeName(dir) != null;
        }

        // The same three the script knows. Only ScarlettPort carries the tuning;
        // the others get the Windows-level work, which is not engine-specific.
        public static readonly string[] Known =
        {
            @"ScarlettPort|engine\target\release\scarlett.exe",
            // VIctory takes the same `run <exe> --execute --console` as
            // ScarlettPort, read from its clap definition. AnyXboxX is gone
            // (451) and its continuation El1xr is a launcher of its own, so
            // this engine is what wave64 can actually drive of that family.
            @"LARP|target\release\larp.exe",
            @"LARP|larp.exe",
            @"longroad|target\release\longroad.exe",
            @"longroad|longroad.exe",
            @"VIctory|target\release\victory.exe",
            @"VIctory|third_party\victory\target\release\victory.exe",
            @"VIctory|victory.exe",
            @"XCL|target\release\xcl.exe",
            @"XCL|xcl.exe",
            // Where `dotnet build -c Release` actually puts it: the repository
            // sets the artifacts output layout, so nothing lands under
            // src\...\bin\Release. Checked on a build here, not guessed.
            @"Five Star Recomp|artifacts\bin\FiveStar.Cli\release\fivestar.exe",
            @"Five Star Recomp|fivestar.exe",
            @"Five Star Recomp|publish\fivestar.exe",
            // TuxBox is absent on purpose: it is not a launcher. build.py makes
            // DLLs that sit beside the game, and its only executable is a shader
            // compiler.
        };

        // The engine's executable in a folder, or null.
        public static string EngineExe(string dir)
        {
            try
            {
                if (string.IsNullOrEmpty(dir)) return null;
                foreach (var k in Known)
                {
                    var exe = Path.Combine(dir, k.Substring(k.IndexOf('|') + 1));
                    if (File.Exists(exe)) return exe;
                }
            }
            catch { }
            return null;
        }

        // What to call the engine in a folder. Several projects ship a
        // victory.exe and they are not the same engine: ours carries an
        // engine.txt, foxhound's release its own Foxhound.exe.
        public static string EngineLabel(string dir)
        {
            var name = RuntimeName(dir);
            if (name == null) return null;
            try
            {
                var exe = EngineExe(dir);
                var tag = Path.Combine(Path.GetDirectoryName(exe), "engine.txt");
                if (File.Exists(tag))
                    using (var r = new StreamReader(tag))
                    {
                        var line = r.ReadLine();
                        if (!string.IsNullOrEmpty(line)) return line.Trim();
                    }
                if (File.Exists(Path.Combine(dir, "Foxhound.exe"))) return "foxhound";
                if (exe.IndexOf("AnyXboxX", StringComparison.OrdinalIgnoreCase) >= 0) return "AnyXboxX";
            }
            catch { }
            return name;
        }

        // Engines found without being told: ours, the one in use, and the
        // folders beside this one. One level, so it stays instant.
        public List<string> Engines()
        {
            var found = new List<string>();
            Action<string> add = d =>
            {
                if (!HasRuntime(d)) return;
                foreach (var f in found) if (string.Equals(f, d, StringComparison.OrdinalIgnoreCase)) return;
                found.Add(d);
            };
            var repo = Repo;
            if (repo != null) add(Path.Combine(repo, "engine"));
            add(Runtime);
            try
            {
                var up = repo == null ? null : Directory.GetParent(repo);
                if (up != null)
                    foreach (var d in Directory.GetDirectories(up.FullName)) add(d);
            }
            catch { }
            return found;
        }

        string Repo
        {
            get { return Profile == null ? null : Directory.GetParent(Path.GetDirectoryName(Profile)).FullName; }
        }

        public static string RuntimeName(string dir)
        {
            try
            {
                if (string.IsNullOrEmpty(dir)) return null;
                foreach (var k in Known)
                {
                    var bar = k.IndexOf('|');
                    if (File.Exists(Path.Combine(dir, k.Substring(bar + 1)))) return k.Substring(0, bar);
                }
                return null;
            }
            catch { return null; }
        }

        public static Paths Resolve()
        {
            var l = new Paths();
            l.ExeDir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\');
            foreach (var root in new[] { l.ExeDir,
                                         Directory.GetParent(l.ExeDir) == null ? null : Directory.GetParent(l.ExeDir).FullName })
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

            var picked = Settings.ScarlettDir;
            if (HasRuntime(picked)) l.Runtime = picked;
            var dir = Environment.GetEnvironmentVariable("SCARLETT_DIR");
            if (l.Runtime == null && !string.IsNullOrEmpty(dir) && HasRuntime(dir)) l.Runtime = dir;
            if (l.Runtime == null && l.Profile != null)
            {
                var repo = Directory.GetParent(Path.GetDirectoryName(l.Profile)).FullName;
                var up = Directory.GetParent(repo);
                foreach (var c in new[] { Path.Combine(repo, "engine"), repo, up == null ? null : Path.Combine(up.FullName, "ScarlettPort") })
                    if (c != null && HasRuntime(c)) { l.Runtime = c; break; }
            }

            // The copy: the folder the person picked wins, then the environment,
            // then game_dir in the runtime's scarlett.toml, then a folder beside
            // the runtime. Same order as the profile script, so the window and
            // the script never disagree about which copy is in use.
            var saved = Settings.GameDir;
            if (HasTitle(saved)) l.Game = saved;
            if (l.Game == null)
            {
                var ge = Environment.GetEnvironmentVariable("SCARLETT_GAME_DIR");
                if (HasTitle(ge)) l.Game = ge;
            }
            if (l.Game == null && l.Runtime != null)
            {
                try
                {
                    foreach (var toml in new[] { Path.Combine(l.Runtime, @"engine\scarlett.toml"),
                                                 Path.Combine(l.Runtime, "victory.toml"),
                                                 Path.Combine(Path.GetDirectoryName(EngineExe(l.Runtime)), "victory.toml") })
                    if (l.Game == null && File.Exists(toml))
                        foreach (var line in File.ReadAllLines(toml))
                        {
                            var m = System.Text.RegularExpressions.Regex.Match(
                                line, @"^\s*game_dir\s*=\s*['""](.+)['""]");
                            if (m.Success && HasTitle(m.Groups[1].Value)) { l.Game = m.Groups[1].Value; break; }
                        }
                }
                catch { }
            }
            if (l.Game == null && l.Runtime != null)
            {
                try
                {
                    var up = Directory.GetParent(l.Runtime);
                    if (up != null)
                        foreach (var d in Directory.GetDirectories(up.FullName))
                            if (HasTitle(d)) { l.Game = d; break; }
                }
                catch { }
            }
            return l;
        }
    }

    // Everything the window can change, kept per user under HKCU\Software\wave64.
    // Values are strings so the registry stays readable with regedit, and so a
    // missing value is simply the default rather than a special case.
    static class Settings
    {
        const string Key = @"Software\wave64";

        public static string Get(string name, string fallback = null)
        {
            try
            {
                using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(Key))
                    return k == null ? fallback : (k.GetValue(name) as string ?? fallback);
            }
            catch { return fallback; }
        }

        public static void Set(string name, string value)
        {
            try
            {
                using (var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(Key))
                    if (k != null)
                    {
                        if (value == null) k.DeleteValue(name, false);
                        else k.SetValue(name, value);
                    }
            }
            catch { }
        }

        public static bool Flag(string name, bool fallback)
        {
            var v = Get(name);
            return v == null ? fallback : v == "1";
        }

        public static void Flag(string name, bool value, bool fallback)
        {
            // Only write when it differs from the default, so the registry shows
            // what was deliberately changed rather than a full dump.
            Set(name, value == fallback ? null : (value ? "1" : "0"));
        }

        public static int Number(string name, int fallback)
        {
            int n;
            return int.TryParse(Get(name) ?? "", out n) ? n : fallback;
        }

        public static string GameDir
        {
            get
            {
                try
                {
                    using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(Key))
                        return k == null ? null : k.GetValue("GameDir") as string;
                }
                catch { return null; }
            }
            set
            {
                try
                {
                    using (var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(Key))
                        if (k != null)
                        {
                            if (string.IsNullOrEmpty(value)) k.DeleteValue("GameDir", false);
                            else k.SetValue("GameDir", value);
                        }
                }
                catch { }
            }
        }

        public static string ScarlettDir
        {
            get
            {
                try
                {
                    using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(Key))
                        return k == null ? null : k.GetValue("ScarlettDir") as string;
                }
                catch { return null; }
            }
            set
            {
                try
                {
                    using (var k = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(Key))
                        if (k != null)
                        {
                            if (string.IsNullOrEmpty(value)) k.DeleteValue("ScarlettDir", false);
                            else k.SetValue("ScarlettDir", value);
                        }
                }
                catch { }
            }
        }

        public static bool Sound { get { return Flag("BootSound", true); } }
    }

    // What the window passes to the script. Every one of these was a
    // command-line switch and nothing else, which meant the window could start
    // the game but not configure it.
    class Options
    {
        public bool SeriesX, Measure, Capture, RayTracing, FastBoot, Look, FileBacked, BootSound, ListLazy, Lockless, PartialWritten, FrontSift, GpuDetile;
        // The most RAM the game may hold unless the player says otherwise, in GB.
        const int MaxRamDefault = 8;
        public int PipelineWaitMs, KeepRamGb, MaxRamGb, ThinThreads, SpareBlocks;
        public string CaptureWindow, CacheDir;

        public static Options Load()
        {
            return new Options
            {
                SeriesX        = Settings.Flag("SeriesX", true),
                Measure        = Settings.Flag("Measure", false),
                Capture        = Settings.Flag("Capture", false),
                RayTracing     = Settings.Flag("RayTracing", false),
                FastBoot       = Settings.Flag("FastBoot", false),
                Look           = Settings.Flag("Look", true),
                FileBacked     = Settings.Flag("FileBacked", true),
                BootSound      = Settings.Flag("BootSound", true),
                ListLazy       = Settings.Flag("ListLazy", false),
                Lockless       = Settings.Flag("Lockless", false),
                PartialWritten = Settings.Flag("PartialWritten", true),
                FrontSift      = Settings.Flag("FrontSift", false),
                GpuDetile      = Settings.Flag("GpuDetile", true),
                PipelineWaitMs = Settings.Number("PipelineWaitMs", -1),
                KeepRamGb      = Settings.Number("KeepRamGb", -1),
                MaxRamGb       = Settings.Number("MaxRamGb", MaxRamDefault),
                ThinThreads    = Settings.Number("ThinThreads", 0),
                SpareBlocks    = Settings.Number("SpareBlocks", 0),
                CaptureWindow  = Settings.Get("CaptureWindow", "0,900,600"),
                CacheDir       = Settings.Get("CacheDir", @"C:\scarlett-cache"),
            };
        }

        public void Save()
        {
            Settings.Flag("SeriesX", SeriesX, true);
            Settings.Flag("Measure", Measure, false);
            Settings.Flag("Capture", Capture, false);
            Settings.Flag("RayTracing", RayTracing, false);
            Settings.Flag("FastBoot", FastBoot, false);
            Settings.Flag("Look", Look, true);
            Settings.Flag("FileBacked", FileBacked, true);
            Settings.Flag("BootSound", BootSound, true);
            Settings.Flag("ListLazy", ListLazy, false);
            Settings.Flag("Lockless", Lockless, false);
            Settings.Flag("PartialWritten", PartialWritten, true);
            Settings.Flag("FrontSift", FrontSift, false);
            Settings.Flag("GpuDetile", GpuDetile, true);
            Settings.Set("PipelineWaitMs", PipelineWaitMs == -1 ? null : PipelineWaitMs.ToString());
            Settings.Set("KeepRamGb", KeepRamGb == -1 ? null : KeepRamGb.ToString());
            Settings.Set("MaxRamGb", MaxRamGb == MaxRamDefault ? null : MaxRamGb.ToString());
            Settings.Set("ThinThreads", ThinThreads == 0 ? null : ThinThreads.ToString());
            Settings.Set("SpareBlocks", SpareBlocks == 0 ? null : SpareBlocks.ToString());
            Settings.Set("CaptureWindow", CaptureWindow == "0,900,600" ? null : CaptureWindow);
            Settings.Set("CacheDir", CacheDir == @"C:\scarlett-cache" ? null : CacheDir);
        }

        // The switches the script takes. Only what differs from its own
        // defaults is passed, so the script stays the place the defaults live.
        public string Switches()
        {
            var a = new List<string>();
            if (!SeriesX)     a.Add("-SeriesS");
            if (Measure)      a.Add("-Measure");
            if (RayTracing)   a.Add("-RayTracing");
            if (FastBoot)     a.Add("-FastBoot");
            if (!Look)        a.Add("-NoLook");
            if (!FileBacked)  a.Add("-NoFileBacked");
            if (ListLazy)     a.Add("-ListLazy");
            if (Lockless)     a.Add("-Lockless");
            if (!PartialWritten) a.Add("-NoPartialWritten");
            if (FrontSift)       a.Add("-FrontSift");
            if (!GpuDetile)      a.Add("-NoGpuDetile");
            if (Capture)
            {
                a.Add("-Capture");
                if (CaptureWindow != "0,900,600") a.Add("-CaptureWindow \"" + CaptureWindow + "\"");
            }
            if (PipelineWaitMs >= 0) a.Add("-PipelineWaitMs " + PipelineWaitMs);
            if (KeepRamGb >= 0)      a.Add("-KeepRamGb " + KeepRamGb);
            if (MaxRamGb > 0)        a.Add("-MaxRamGb " + Math.Max(4, MaxRamGb));
            if (ThinThreads > 0)     a.Add("-ThinThreads " + ThinThreads);
            if (SpareBlocks > 0)     a.Add("-SpareBlocks " + SpareBlocks);
            if (!string.IsNullOrEmpty(CacheDir) && CacheDir != @"C:\scarlett-cache")
                a.Add("-CacheDir \"" + CacheDir + "\"");
            return string.Join(" ", a.ToArray());
        }

        // One line for the window, so the current configuration is visible
        // without opening the dialog.
        public string Summary()
        {
            var bits = new List<string>();
            bits.Add(SeriesX ? "Series X" : "Series S");
            bits.Add(PipelineWaitMs >= 0 ? PipelineWaitMs + " ms wait" : "auto wait");
            bits.Add(MaxRamGb > 0 ? MaxRamGb + " GB RAM" : "no RAM limit");
            if (KeepRamGb == 0) bits.Add("no RAM hold");
            else if (KeepRamGb > 0) bits.Add(KeepRamGb + " GB held");
            if (ThinThreads > 0) bits.Add(ThinThreads + " rec. threads");
            if (SpareBlocks > 0) bits.Add(SpareBlocks + " spare blocks");
            if (!Look) bits.Add("picture fixes off");
            if (!FileBacked) bits.Add("page pool on the page file");
            if (RayTracing) bits.Add("ray tracing");
            if (Measure) bits.Add("measuring");
            if (Capture) bits.Add("capturing");
            if (ListLazy) bits.Add("lazy lists");
            if (Lockless) bits.Add("lockless refresh");
            if (!PartialWritten) bits.Add("no partial re-read");
            if (FrontSift) bits.Add("front sift");
            if (!GpuDetile) bits.Add("detile on the PC");
            return string.Join("  \u00b7  ", bits.ToArray());
        }
    }

    // What the window reports. Read live, never assumed.
    class Status
    {
        public long RamMb, CommitLimitMb, FreeCommitMb, CardMb, CacheFreeMb;
        public int PipelinesBuilt, PipelinesRefused;
        public bool RuntimeFound, ProfileFound;

        // Pipelines are good for one driver and one engine. The ledger does not
        // say which, so the script leaves a key beside it (the same one).
        public bool PipelinesStale;

        static bool Stale(Paths l)
        {
            try
            {
                var exe = Paths.EngineExe(l.Runtime);
                if (exe == null || !Path.GetFileName(exe).Equals("victory.exe", StringComparison.OrdinalIgnoreCase)) return false;
                var versions = new SortedSet<string>(StringComparer.Ordinal);
                using (var q = new ManagementObjectSearcher("SELECT DriverVersion FROM Win32_VideoController"))
                    foreach (ManagementObject o in q.Get())
                        if (o["DriverVersion"] != null) versions.Add((string)o["DriverVersion"]);
                var key = string.Join(",", versions) + "|" + Path.GetFullPath(exe).ToLowerInvariant() + "|" + new FileInfo(exe).Length;
                var stamp = Path.Combine(l.Cache, @"pipelines\wave64-warm.txt");
                if (!File.Exists(stamp)) return true;
                using (var r = new StreamReader(stamp)) return r.ReadLine() != key;
            }
            catch { return false; }
        }

        // Upstream asks for RAM plus page file to reach 52 GB.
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

            s.PipelinesStale   = Stale(l);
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
                                    long mb = Convert.ToInt64(v) / (1024 * 1024);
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

    // A dashboard tile. It is the navigation: activating it does the thing.
    // Selection is a ring that follows focus, and the tile lifts slightly,
    // which is what makes a grid of these read as a console dashboard rather
    // than a row of buttons.
    class XTile : Control
    {
        public string Title = "", Sub = "", Figure = "";
        public Color FigureColor = Palette.Ink;
        public bool Hero;
        // A button rather than a dashboard tile: accent fill, title centred, no mark.
        public bool Accent, Center;
        public double Meter = -1;
        public Color MeterColor = Palette.Amd;
        bool hot, down;

        public XTile()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            Cursor = Cursors.Hand;
            TabStop = true;
        }

        protected override void OnMouseEnter(EventArgs e) { hot = true;  Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hot = false; down = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { down = true; Focus(); Invalidate(); base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e)   { down = false; Invalidate(); base.OnMouseUp(e); }
        protected override void OnGotFocus(EventArgs e)  { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
        protected override bool IsInputKey(Keys k) { return k == Keys.Enter || k == Keys.Space || base.IsInputKey(k); }
        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (Enabled && (e.KeyCode == Keys.Enter || e.KeyCode == Keys.Space))
                InvokeOnClick(this, EventArgs.Empty);
            base.OnKeyDown(e);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;

            // The lift: the tile grows a little under the pointer or focus, the
            // way a selected tile does on a console dashboard.
            int lift = (Enabled && (hot || Focused)) ? 0 : 3;
            var r = new Rectangle(lift, lift, Width - 1 - lift * 2, Height - 1 - lift * 2);
            int radius = Hero ? 14 : 10;

            // The hero is a dark tile with a red cast and a red edge, not a flat
            // red block: on a console dashboard the big tile is artwork, and a
            // slab of accent colour reads as a warning, not as the main action.
            using (var p = Draw.Round(r, radius))
            {
                if (Hero && Enabled)
                {
                    var top = down ? Color.FromArgb(255, 52, 18, 21)
                            : hot || Focused ? Color.FromArgb(255, 58, 21, 24)
                            : Color.FromArgb(255, 42, 18, 20);
                    using (var b = new LinearGradientBrush(
                               new Rectangle(r.X, r.Y, r.Width, r.Height + 1),
                               top, Palette.Tile, LinearGradientMode.Vertical))
                        g.FillPath(b, p);
                }
                else
                {
                    Color fill = !Enabled ? Palette.Strip
                               : Accent ? (down ? Palette.AmdDeep
                                           : hot || Focused ? Color.FromArgb(255, 255, 45, 52) : Palette.Amd)
                               : down ? Palette.Tile
                               : hot || Focused ? Palette.TileHot : Palette.Tile;
                    using (var b = new SolidBrush(fill)) g.FillPath(b, p);
                }

                using (var pen = new Pen(Hero && Enabled ? Color.FromArgb(120, 237, 28, 36) : Palette.Rule))
                    g.DrawPath(pen, p);
            }

            // The hero's red edge: the accent as a stripe, which is enough.
            if (Hero && Enabled)
                using (var clip = Draw.Round(r, radius))
                {
                    var old = g.Clip;
                    g.SetClip(clip, CombineMode.Intersect);
                    using (var b = new SolidBrush(Palette.Amd))
                        g.FillRectangle(b, r.X, r.Y, 4, r.Height);
                    g.Clip = old;
                }

            // Selection ring, outside the tile, only on keyboard or pointer focus.
            if (Enabled && Focused)
                using (var pen = new Pen(Palette.Ink, 2f))
                using (var p = Draw.Round(Rectangle.Inflate(r, 3, 3), radius + 3))
                    g.DrawPath(pen, p);

            int padX = Hero ? 22 : 15;
            Color ink = !Enabled ? Palette.Faint : Palette.Ink;

            // Content sits top-aligned with the subtitle pinned to the bottom,
            // so a tile never has a void in the middle.
            int y = r.Y + (Hero ? 22 : 14);

            if (Hero)
            {
                Draw.Mark(g, r.X + padX + 20, y + 20, 19, 2.3f, 22);
                y += 52;
            }

            using (var f = new Font("Segoe UI Semibold", Hero ? 23f : 11.5f))
            using (var b = new SolidBrush(Accent && Enabled ? Color.White : ink))
            {
                if (Center)
                {
                    using (var sf = new StringFormat { Alignment = StringAlignment.Center,
                                                       LineAlignment = StringAlignment.Center })
                        g.DrawString(Title, f, b, r, sf);
                    y = r.Bottom;
                }
                else
                {
                    g.DrawString(Title, f, b, r.X + padX - 2, y);
                    y += (int)Math.Ceiling(f.GetHeight(g)) + 6;
                }
            }

            if (Meter >= 0)
            {
                var track = new Rectangle(r.X + padX, y, r.Width - padX * 2, 5);
                using (var b = new SolidBrush(Color.FromArgb(255, 8, 8, 8)))
                using (var p = Draw.Round(track, 3)) g.FillPath(b, p);
                int w = (int)Math.Round(track.Width * Math.Min(1.0, Math.Max(0.0, Meter)));
                if (w > 3)
                    using (var b = new SolidBrush(MeterColor))
                    using (var p = Draw.Round(new Rectangle(track.X, track.Y, w, track.Height), 3))
                        g.FillPath(b, p);
            }

            if (!string.IsNullOrEmpty(Sub))
                using (var f = new Font("Segoe UI", 8.25f))
                using (var b = new SolidBrush(!Enabled ? Palette.Faint : Palette.Dim))
                using (var sf = new StringFormat
                {
                    Trimming = StringTrimming.EllipsisCharacter,
                    FormatFlags = StringFormatFlags.LineLimit,
                })
                {
                    int h = (int)Math.Ceiling(f.GetHeight(g)) + 2;
                    g.DrawString(Sub, f, b,
                        new RectangleF(r.X + padX, r.Bottom - h - 12, r.Width - padX * 2, h), sf);
                }
        }
    }

    // The window and taskbar icon, taken from the executable's own resource so
    // there is one source for it (build.ps1 embeds it with /win32icon).
    static class AppIcon
    {
        static Icon cached;
        static bool tried;

        public static Icon Load()
        {
            if (tried) return cached;
            tried = true;
            try { cached = Icon.ExtractAssociatedIcon(Application.ExecutablePath); }
            catch { cached = null; }
            return cached;
        }
    }

    // Boot screen: the ring sweeps round, the two half-waves come in from the
    // sides and meet, then the name fades up, with the boot sound under it.
    class BootScreen : Form
    {
        readonly Timer clock = new Timer { Interval = 16 };
        int ms;
        const int Span = 2100;

        public BootScreen()
        {
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(560, 320);
            BackColor = Palette.Ground;
            ShowInTaskbar = false;
            DoubleBuffered = true;
            KeyPreview = true;
            clock.Tick += (s, e) =>
            {
                ms += clock.Interval;
                if (ms >= Span) { clock.Stop(); Close(); }
                else Invalidate();
            };
            Click += (s, e) => Close();
            KeyDown += (s, e) => Close();
        }

        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            if (Settings.Sound) BootSound.Play();
            clock.Start();
        }
        protected override void OnFormClosed(FormClosedEventArgs e) { clock.Dispose(); base.OnFormClosed(e); }

        static double Ease(double t) { t = Math.Min(1, Math.Max(0, t)); return 1 - Math.Pow(1 - t, 3); }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;

            float cx = ClientSize.Width / 2f, cy = 132f, r = 54f;

            double ring = Ease(ms / 700.0);
            if (ring > 0)
                using (var pen = new Pen(Palette.Amd, 3f))
                    g.DrawArc(pen, cx - r, cy - r, r * 2, r * 2, -90, (float)(360 * ring));

            double wave = Ease((ms - 300) / 1000.0);
            if (wave > 0)
            {
                float reach = (float)(r * 1.15 * wave);
                using (var pen = new Pen(Palette.Amd, 5f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                    g.DrawBeziers(pen, Draw.Half(cx, cy, r, -1, reach));
                using (var pen = new Pen(Palette.AmdDeep, 5f) { StartCap = LineCap.Round, EndCap = LineCap.Round })
                    g.DrawBeziers(pen, Draw.Half(cx, cy, r, 1, reach));
            }

            double name = Ease((ms - 1100) / 700.0);
            if (name > 0)
            {
                int a = (int)(255 * Math.Min(1, name));
                using (var f = new Font("Segoe UI Semibold", 26f))
                using (var b = new SolidBrush(Color.FromArgb(a, Palette.Ink)))
                using (var sf = new StringFormat { Alignment = StringAlignment.Center })
                    g.DrawString("wave64", f, b, cx, cy + r + 20, sf);
                using (var f = new Font("Segoe UI", 8.25f))
                using (var b = new SolidBrush(Color.FromArgb((int)(a * 0.7), Palette.Dim)))
                using (var sf = new StringFormat { Alignment = StringAlignment.Center })
                    g.DrawString("AMD profile for the ScarlettPort runtime", f, b, cx, cy + r + 66, sf);
            }
        }
    }

    // Every switch the script takes, in a window. Each row says what it does
    // and what the cost is, because several of these are trade-offs rather than
    // improvements and a settings page that hides that is worse than no page.
    class SettingsForm : Form
    {
        readonly Options o;
        readonly Panel body = new Panel { AutoScroll = true, BackColor = Palette.Ground };
        int y = 8;

        public SettingsForm(Options opts)
        {
            o = opts;
            Text = "wave64 — settings";
            BackColor = Palette.Ground;
            ForeColor = Palette.Ink;
            Font = new Font("Segoe UI", 9f);
            ClientSize = new Size(620, 640);
            MinimumSize = new Size(520, 420);
            StartPosition = FormStartPosition.CenterParent;
            FormBorderStyle = FormBorderStyle.Sizable;
            MaximizeBox = false;
            Icon = AppIcon.Load();

            body.Dock = DockStyle.Fill;
            Controls.Add(body);

            Head("Picture");
            Check("Series X profile", "On. The title picks its resolution and its memory budgets by the console it is told it is on, so this is not cosmetic: as a Series S it is given 7,776 MiB in one range instead of 10 GiB GPU-optimal plus 3.5 GiB standard, renders 1280x720 inside, and streams harder to stay inside that budget — which is what makes scenery arrive late. A run here was committing 25.1 GB as a Series S against a commit limit of 81.8 GB, so the roughly 6 GB more has room. Turn it off on a machine with a small pagefile.",
                  () => o.SeriesX, v => o.SeriesX = v);
            Check("Picture fixes", "The settings upstream settled on for the picture, which `scarlett run` does not apply by itself. Off is for debugging only.",
                  () => o.Look, v => o.Look = v);
            Check("Ray tracing", "Upstream calls the structure builder broken, and the AMD fork that shipped it reported 1.1-1.3 fps. Expect faults.",
                  () => o.RayTracing, v => o.RayTracing = v);

            Head("Speed and stalls");
            Number("Pipeline wait (ms)", "Blank for automatic: 200 once a preload has filled the library, 750 when nothing is prebuilt. Higher means freezes while a shader compiles; lower means objects appear a frame or two late.",
                   () => o.PipelineWaitMs, v => o.PipelineWaitMs = v, -1);
            Number("Recording threads", "Blank for the profile's own choice, which is 12 from 16 logical CPUs. Taken from AnyXboxX, who measured 8/6/4 at 19.6 fps median against 23.8 for 12/8/6 on their own machine.",
                   () => o.ThinThreads, v => o.ThinThreads = v, 0);

            Number("Spare texture blocks", "Blank for the profile's choice: 32 once a preload has filled the library, 16 before. Each is 64 MiB of card memory kept ready; the pool was drawn from 391,577 times in one session here, and an upload that finds it empty allocates instead of reusing.",
                   () => o.SpareBlocks, v => o.SpareBlocks = v, 0);

            Head("Memory");
            Number("RAM limit (GB)", "Blank for 8, 0 for no limit. The most RAM the game may hold: without one it sat at 18 to 20 GB here. What does not fit goes to the page file, and wave64 X sends out first the textures the card already has a copy of. It does not lower what the game commits, so keep a large page file, on an SSD. If the game stutters, raise it.",
                   () => o.MaxRamGb, v => o.MaxRamGb = v, 8);
            Number("Hold in RAM (GB)", "Blank for half of installed RAM, 0 to turn it off; never more than half the limit above. Stops Windows trimming the title's working set out to the page file; other programs are paged instead.",
                   () => o.KeepRamGb, v => o.KeepRamGb = v, -1);
            Check("Page pool on sparse files", "Keeps the title's page pool off the Windows commit limit. Off puts it back on the page file, where it held 3,977 MB of commit for 0 MB resident here.",
                  () => o.FileBacked, v => o.FileBacked = v);
            TextRow("Runtime cache", "Shaders and pipelines. Keep it on your fastest disk; it grows past a gigabyte.",
                 () => o.CacheDir, v => o.CacheDir = v);

            Check("Lazy host lists", "Unmeasured, and off in the engine. Each title list otherwise holds a host list at all times with two command allocators; with this on, lists the title does not reset hold nothing. A memory candidate, not a speed one.",
                  () => o.ListLazy, v => o.ListLazy = v);

            Check("Sift out refreshes that copy nothing", "Off, as the engine has it. This was on here for one release, reasoned from the engine's own words that without it the asking ahead takes all of them. The measurement disproved that: off, 1.40 ms sifting and 9.31 ms copying on the threads; on, 1.02 ms sifting and 12.51 ms copying — and the asking ahead covered ZERO ranges either way, so there was never any waste for the sift to remove. Kept here so the measurement can be repeated on other hardware. The copying figures are not a clean A/B, since the second run was also a Series X with more refreshes in it, so read them as no benefit found rather than a 3 ms cost.",
                  () => o.FrontSift, v => o.FrontSift = v);

            Check("Detile title textures on the card", "On. The engine leaves this off, so every changed title texture is walked element run by element run on the PC. A run here measured 3.0-4.1 ms a frame for 14.6-31.5 textures on the PC and 0 dispatches on the card, with the card about 62% busy, 26.6 ms of a 41.2 ms frame. Only the layout's address arithmetic moves; the PC still asks the write watch, hashes the memory and copies it whole. The engine's own note is that a unit test compares the two byte for byte, and that it handles linear and every mode without pipe or bank XOR — the only modes this title's textures used here. If the shader cannot be made the engine detiles on the PC anyway. Turn it off if a texture ever comes out wrong.",
                  () => o.GpuDetile, v => o.GpuDetile = v);

            Check("Re-read a part-loaded texture every frame", "On. The engine leaves this off, and its own comment names the symptom: a texture streamed into pages still holding another texture's bytes is read with those, and keeps them for up to 30 frames after its own texels land — blocks of noise on the shirt of a close-up. At the frame rates here, 30 frames is over two seconds. On, a write the guards see makes it re-read the next frame. It costs frame time, because reading around unmapped pages is slow. Turn it off if you would rather have the milliseconds than the close-up.",
                  () => o.PartialWritten, v => o.PartialWritten = v);

            Check("Lockless texture refresh", "Unmeasured, and off in the engine. Reads a texture's memory for a refresh without the mapping lock; the engine checks a change counter before and after, gives up if it moved, keeps streamed mip selection on the locked path and falls back to it on any failure. Refreshes cost 22.1 ms of a 78.8 ms submitting thread here, so this is where the time is. It will not get you to 30 fps: removing every one of those milliseconds still leaves 56.7 ms, which is 17.6 fps.",
                  () => o.Lockless, v => o.Lockless = v);

            Head("Diagnostics");
            Check("Measure frames", "Writes the frame line and a CPU log, and a memory sample every five seconds.",
                  () => o.Measure, v => o.Measure = v);
            Check("Capture frames", "Saves PNGs of presented frames into profile\\logs\\captures. Needs a runtime built with --features diagnostics.",
                  () => o.Capture, v => o.Capture = v);
            TextRow("Capture window", "<from>,<to>[,<every>] seconds after the world's first heavy frame. A cutscene lands at the same time in every run, not the same frame.",
                 () => o.CaptureWindow, v => o.CaptureWindow = v);
            Check("Skip logos and menus", "Testing only.", () => o.FastBoot, v => o.FastBoot = v);
            Check("Boot sound", "The chime on the boot screen.", () => o.BootSound, v => o.BootSound = v);

            var ok = new XTile { Title = "Save", Accent = true, Center = true, Width = 128, Height = 40 };
            var no = new XTile { Title = "Cancel", Center = true, Width = 128, Height = 40 };
            ok.Click += (s, e) => { foreach (var a in apply) a(); o.Save(); DialogResult = DialogResult.OK; Close(); };
            no.Click += (s, e) => { DialogResult = DialogResult.Cancel; Close(); };
            var bar = new Panel { Dock = DockStyle.Bottom, Height = 58, BackColor = Palette.Strip };
            bar.Controls.Add(ok); bar.Controls.Add(no);
            bar.Resize += (s, e) =>
            {
                ok.Location = new Point(bar.Width - 24 - ok.Width, 10);
                no.Location = new Point(bar.Width - 24 - ok.Width - 12 - no.Width, 10);
            };
            Controls.Add(bar);
            bar.PerformLayout();
            ok.Location = new Point(bar.Width - 24 - ok.Width, 10);
            no.Location = new Point(bar.Width - 24 - ok.Width - 12 - no.Width, 10);
        }

        readonly List<Action> apply = new List<Action>();

        void Head(string text)
        {
            y += (y > 8) ? 14 : 0;
            var l = new Label
            {
                Text = text.ToUpperInvariant(), AutoSize = false, Height = 22,
                Font = new Font("Segoe UI", 7.5f, FontStyle.Bold),
                ForeColor = Palette.Amd, Left = 22, Top = y, Width = 560,
            };
            body.Controls.Add(l);
            y += 26;
        }

        Label Why(string why)
        {
            var l = new Label
            {
                Text = why, AutoSize = false, Font = new Font("Segoe UI", 8.25f),
                ForeColor = Palette.Faint, Left = 44, Top = y, Width = 540, Height = 32,
            };
            body.Controls.Add(l);
            y += 36;
            return l;
        }

        void Check(string label, string why, Func<bool> get, Action<bool> set)
        {
            var c = new CheckBox
            {
                Text = label, Checked = get(), AutoSize = false,
                Left = 22, Top = y, Width = 560, Height = 22,
                ForeColor = Palette.Ink, BackColor = Palette.Ground,
                FlatStyle = FlatStyle.Flat, Font = new Font("Segoe UI", 9.5f),
            };
            body.Controls.Add(c);
            y += 24;
            Why(why);
            apply.Add(() => set(c.Checked));
        }

        void Number(string label, string why, Func<int> get, Action<int> set, int auto)
        {
            var l = new Label { Text = label, AutoSize = false, Left = 22, Top = y + 4, Width = 220,
                                Height = 20, ForeColor = Palette.Ink, Font = new Font("Segoe UI", 9.5f) };
            var t = new TextBox
            {
                Left = 250, Top = y, Width = 110, BackColor = Palette.Tile, ForeColor = Palette.Ink,
                BorderStyle = BorderStyle.FixedSingle, Font = new Font("Segoe UI", 9.5f),
                Text = get() == auto ? "" : get().ToString(),
            };
            var hint = new Label { Text = "blank = automatic", AutoSize = false, Left = 370, Top = y + 4,
                                   Width = 200, Height = 20, ForeColor = Palette.Faint,
                                   Font = new Font("Segoe UI", 8.25f) };
            body.Controls.Add(l); body.Controls.Add(t); body.Controls.Add(hint);
            y += 26;
            Why(why);
            apply.Add(() =>
            {
                int n;
                set(string.IsNullOrWhiteSpace(t.Text) ? auto : (int.TryParse(t.Text.Trim(), out n) ? n : auto));
            });
        }

        void TextRow(string label, string why, Func<string> get, Action<string> set)
        {
            var l = new Label { Text = label, AutoSize = false, Left = 22, Top = y + 4, Width = 220,
                                Height = 20, ForeColor = Palette.Ink, Font = new Font("Segoe UI", 9.5f) };
            var t = new TextBox
            {
                Left = 250, Top = y, Width = 320, BackColor = Palette.Tile, ForeColor = Palette.Ink,
                BorderStyle = BorderStyle.FixedSingle, Font = new Font("Segoe UI", 9.5f), Text = get() ?? "",
            };
            body.Controls.Add(l); body.Controls.Add(t);
            y += 26;
            Why(why);
            apply.Add(() => set(t.Text.Trim()));
        }
    }

    // A bar for the preload, which is the one thing here that takes long enough
    // to need one. The time left is measured from this run's own rate rather
    // than assumed: the two preloads recorded here ran at about 2,400 and about
    // 560 pipelines a minute, because what is left after a first pass is the
    // slow remainder. A fixed estimate would be wrong by a factor of four.
    class Progress : Control
    {
        public double Fraction;      // below 0 while there is nothing to show yet
        public string Line = "";

        public Progress()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            Height = 56;
            TabStop = false;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
            var r = new Rectangle(0, 0, Width - 1, Height - 1);
            using (var b = new SolidBrush(Palette.Strip))
            using (var p = Draw.Round(r, 10)) g.FillPath(b, p);

            var track = new Rectangle(r.X + 16, r.Y + 34, r.Width - 32, 8);
            using (var b = new SolidBrush(Color.FromArgb(255, 8, 8, 8)))
            using (var p = Draw.Round(track, 4)) g.FillPath(b, p);

            if (Fraction >= 0)
            {
                int w = (int)Math.Round(track.Width * Math.Min(1.0, Math.Max(0.0, Fraction)));
                if (w > 5)
                    using (var b = new SolidBrush(Palette.Amd))
                    using (var p = Draw.Round(new Rectangle(track.X, track.Y, w, track.Height), 4))
                        g.FillPath(b, p);
            }
            else
            {
                // Nothing to divide by yet: a quiet sweep rather than a fake 0%.
                int w = track.Width / 5;
                int x = track.X + (int)(((Environment.TickCount / 12) % (track.Width + w)) - w);
                var seg = Rectangle.Intersect(track, new Rectangle(x, track.Y, w, track.Height));
                if (seg.Width > 5)
                    using (var b = new SolidBrush(Palette.AmdDeep))
                    using (var p = Draw.Round(seg, 4)) g.FillPath(b, p);
            }

            using (var f = new Font("Segoe UI", 9f))
            using (var b = new SolidBrush(Palette.Ink))
                g.DrawString(Line, f, b, r.X + 16, r.Y + 10);
        }
    }

    // The title while it runs: found by its engine's executable, read from the
    // render window's own caption ("... 28 fps 35.7 ms/frame 3400 draws/frame"),
    // which every engine of this family keeps up to date. Nothing is injected.
    class Game
    {
        delegate bool EnumProc(IntPtr h, IntPtr l);
        [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowTextW(IntPtr h, StringBuilder s, int n);
        [DllImport("user32.dll")] static extern bool PostMessageW(IntPtr h, uint m, IntPtr w, IntPtr l);

        static readonly System.Text.RegularExpressions.Regex Caption =
            new System.Text.RegularExpressions.Regex(@"([0-9.]+) fps ([0-9.]+) ms/frame ([0-9]+) draws/frame");

        // Under this many draws a frame it is a menu or a loading screen, and
        // its frame rate says nothing about the game.
        public const int WorldDraws = 300;

        readonly string exe;
        Process proc;
        IntPtr window;
        TimeSpan cpuWas;
        DateTime cpuAt, seen;

        public double Fps, Ms, Cores;
        public int Draws;
        public long PrivateMb, ResidentMb;
        public readonly List<float> History = new List<float>();
        readonly List<double> world = new List<double>();
        public long PeakMb;

        public Game(string enginePath) { exe = enginePath; }

        public bool Found { get { return proc != null; } }
        public bool HasWindow { get { return window != IntPtr.Zero; } }
        public TimeSpan Played { get { return proc == null ? TimeSpan.Zero : DateTime.UtcNow - seen; } }

        public void Sample()
        {
            var now = DateTime.UtcNow;
            try
            {
                if (proc == null)
                {
                    foreach (var p in Process.GetProcessesByName(Path.GetFileNameWithoutExtension(exe)))
                    {
                        bool ours = false;
                        try { ours = string.Equals(p.MainModule.FileName, exe, StringComparison.OrdinalIgnoreCase); } catch { }
                        if (ours && proc == null) { proc = p; seen = now; cpuAt = now; cpuWas = p.TotalProcessorTime; }
                        else p.Dispose();
                    }
                    if (proc == null) return;
                }
                proc.Refresh();
                // Pipelines are prepared by the same program before the game is.
                if (proc.HasExited) { proc.Dispose(); proc = null; return; }
                PrivateMb  = proc.PrivateMemorySize64 >> 20;
                ResidentMb = proc.WorkingSet64 >> 20;
                PeakMb = Math.Max(PeakMb, ResidentMb);
                var cpu = proc.TotalProcessorTime;
                var span = (now - cpuAt).TotalSeconds;
                if (span > 0.2) { Cores = (cpu - cpuWas).TotalSeconds / span; cpuWas = cpu; cpuAt = now; }
            }
            catch { return; }

            Fps = Ms = 0; Draws = 0;
            uint want = (uint)proc.Id;
            EnumWindows((h, l) =>
            {
                uint pid;
                GetWindowThreadProcessId(h, out pid);
                if (pid != want) return true;
                var sb = new StringBuilder(512);
                GetWindowTextW(h, sb, sb.Capacity);
                var m = Caption.Match(sb.ToString());
                if (!m.Success) return true;
                var inv = System.Globalization.CultureInfo.InvariantCulture;
                window = h;
                double.TryParse(m.Groups[1].Value, System.Globalization.NumberStyles.Float, inv, out Fps);
                double.TryParse(m.Groups[2].Value, System.Globalization.NumberStyles.Float, inv, out Ms);
                int.TryParse(m.Groups[3].Value, out Draws);
                return false;
            }, IntPtr.Zero);

            History.Add((float)Fps);
            if (History.Count > 180) History.RemoveAt(0);
            if (Draws >= WorldDraws) world.Add(Fps);
        }

        // Asks the title to close as its close button does (SC_CLOSE): it leaves a
        // bare WM_CLOSE unanswered.
        public bool AskToClose()
        {
            return window != IntPtr.Zero && PostMessageW(window, 0x0112, (IntPtr)0xF060, IntPtr.Zero);
        }

        public void Kill() { try { if (proc != null && !proc.HasExited) proc.Kill(); } catch { } }

        // One line about the session, from samples taken in the world only.
        public string Summary()
        {
            if (world.Count < 10) return null;
            var s = new List<double>(world);
            s.Sort();
            return string.Format("{0:0} fps median, {1:0} at the slowest 5%, {2:0.0} GB of RAM at most",
                s[s.Count / 2], s[s.Count / 20], PeakMb / 1024.0);
        }
    }

    // The figures while the title runs, with the last three minutes of frame
    // rate against the 30 fps line.
    class LivePanel : Control
    {
        public Game Game;

        public LivePanel()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            Height = 92;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            var g = e.Graphics;
            g.Clear(Palette.Ground);
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;
            using (var b = new SolidBrush(Palette.Strip))
            using (var p = Draw.Round(new Rectangle(0, 0, Width - 1, Height - 1), 10)) g.FillPath(b, p);
            if (Game == null) return;

            bool world = Game.Draws >= Game.WorldDraws;
            var none = "\u2014";
            var cells = new[]
            {
                new[] { Game.HasWindow ? Game.Fps.ToString("0") : none, "fps" },
                new[] { Game.HasWindow ? Game.Ms.ToString("0.0") : none, "ms a frame" },
                new[] { Game.Found ? (Game.ResidentMb / 1024.0).ToString("0.0") : none, "GB of RAM" },
                new[] { Game.Found ? Game.Cores.ToString("0.0") : none, "CPU cores" },
                new[] { Game.Found ? string.Format("{0}:{1:00}", (int)Game.Played.TotalMinutes, Game.Played.Seconds) : none,
                        !Game.HasWindow ? "preparing" : world ? "in the world" : "menu or loading" },
            };
            int cw = Math.Min(118, (int)(Width * 0.62) / cells.Length);
            for (int i = 0; i < cells.Length; i++)
            {
                var ink = i == 0 && world ? (Game.Fps >= 29 ? Palette.Ok : Palette.Warn) : Palette.Ink;
                using (var f = new Font("Segoe UI Semibold", 19f))
                using (var b = new SolidBrush(ink)) g.DrawString(cells[i][0], f, b, 14 + i * cw, 14);
                using (var f = new Font("Segoe UI", 8.25f))
                using (var b = new SolidBrush(Palette.Dim)) g.DrawString(cells[i][1], f, b, 18 + i * cw, 56);
            }

            var r = new Rectangle(24 + cells.Length * cw, 14, Width - 40 - cells.Length * cw, Height - 28);
            if (r.Width < 60) return;
            const float top = 60f;
            float y30 = r.Bottom - r.Height * 30f / top;
            using (var pen = new Pen(Palette.Rule) { DashStyle = DashStyle.Dash }) g.DrawLine(pen, r.X, y30, r.Right, y30);
            using (var f = new Font("Segoe UI", 7.5f))
            using (var b = new SolidBrush(Palette.Faint)) g.DrawString("30", f, b, r.X, y30 - 14);
            if (Game.History.Count < 2) return;
            var pts = new PointF[Game.History.Count];
            for (int i = 0; i < pts.Length; i++)
                pts[i] = new PointF(r.Right - (pts.Length - 1 - i) * r.Width / 179f,
                                    r.Bottom - r.Height * Math.Min(top, Game.History[i]) / top);
            using (var pen = new Pen(Palette.Amd, 1.8f)) g.DrawLines(pen, pts);
        }
    }

    class Shell : Form
    {
        readonly Paths layout = Paths.Resolve();
        Status status;

        readonly XTile play    = new XTile { Hero = true, Title = "Play" };
        readonly XTile preload = new XTile { Title = "Build pipelines" };
        readonly XTile choose  = new XTile { Title = "Game folder" };
        readonly XTile runtime = new XTile { Title = "Engine" };
        readonly XTile verify  = new XTile { Title = "Verify files" };
        readonly XTile pagef   = new XTile { Title = "Fix page file" };
        readonly XTile logs    = new XTile { Title = "Open logs" };
        readonly XTile settings = new XTile { Title = "Settings" };
        readonly XTile refresh = new XTile { Title = "Refresh" };
        Options opts = Options.Load();

        readonly TextBox output = new TextBox();
        readonly Progress bar = new Progress { Visible = false };
        readonly Timer tick = new Timer { Interval = 1000 };
        readonly LivePanel live = new LivePanel { Visible = false };
        readonly Timer watch = new Timer { Interval = 1000 };
        Game game;
        DateTime closeAsked = DateTime.MaxValue;

        // Preload progress. `total` comes from the runtime's own line; `done`
        // is the ledger it appends to, so both are read rather than guessed.
        int preTotal, preBase;
        DateTime preStart;
        readonly List<KeyValuePair<DateTime, int>> preSamples = new List<KeyValuePair<DateTime, int>>();
        bool preloading;
        Process running;
        string stripLeft = "", stripRight = "";

        public Shell()
        {
            Text = "wave64";
            BackColor = Palette.Ground;
            ForeColor = Palette.Ink;
            Font = new Font("Segoe UI", 9f);
            ClientSize = new Size(1020, 600);
            MinimumSize = new Size(720, 520);
            StartPosition = FormStartPosition.CenterScreen;
            DoubleBuffered = true;
            Icon = AppIcon.Load();

            foreach (var t in new[] { play, runtime, choose, preload, settings, verify, pagef, logs, refresh })
                Controls.Add(t);
            settings.Click += (s, e) =>
            {
                using (var f = new SettingsForm(opts))
                    if (f.ShowDialog(this) == DialogResult.OK)
                    {
                        opts = Options.Load();
                        Append("settings saved: " + opts.Summary());
                        Refresh2();
                    }
            };

            play.Click    += (s, e) => { if (game != null) StopGame(); else Play(); };
            watch.Tick    += (s, e) => WatchTick();
            preload.Click += (s, e) =>
            {
                preloading = true; preTotal = 0; preStart = DateTime.UtcNow;
                preBase = DoneCount(); preSamples.Clear();
                bar.Fraction = -1; bar.Line = "Starting the preload…"; bar.Visible = true;
                tick.Start(); OnResize(EventArgs.Empty);
                Run("-Preload -NoLaunch " + opts.Switches());
            };
            runtime.Click += (s, e) => ChooseRuntime();
            choose.Click  += (s, e) => Choose();
            verify.Click  += (s, e) => Verify();
            pagef.Click   += (s, e) => Elevate();
            logs.Click    += (s, e) => OpenLogs();
            refresh.Click += (s, e) => Refresh2();

            output.Multiline = true;
            output.ReadOnly = true;
            output.ScrollBars = ScrollBars.Vertical;
            output.BackColor = Color.FromArgb(255, 8, 8, 8);
            output.ForeColor = Palette.Dim;
            output.BorderStyle = BorderStyle.FixedSingle;
            output.Font = new Font("Consolas", 8.5f);
            output.WordWrap = false;
            output.TabStop = false;
            Controls.Add(output);
            Controls.Add(bar);
            Controls.Add(live);
            tick.Tick += (s, e) => PreloadTick();

            Refresh2();
        }

        // A light title bar over a dark window looks like a mistake. Windows 10
        // 2004 and later honour this; older builds ignore it, which is fine.
        [DllImport("dwmapi.dll")]
        static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            try
            {
                int on = 1;
                if (DwmSetWindowAttribute(Handle, 20, ref on, sizeof(int)) != 0)
                    DwmSetWindowAttribute(Handle, 19, ref on, sizeof(int));   // pre-20H1 name
            }
            catch { }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            var g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.ClearTypeGridFit;

            Draw.Mark(g, 46, 44, 19, 2.3f, 22);

            using (var f = new Font("Segoe UI Semibold", 16f))
            using (var b = new SolidBrush(Palette.Ink))
                g.DrawString("wave64", f, b, 76, 24);
            using (var f = new Font("Segoe UI", 8.25f))
            using (var b = new SolidBrush(Palette.Dim))
                g.DrawString("Game launcher  \u00b7  " + (Paths.EngineLabel(layout.Runtime) ?? "no engine yet"), f, b, 78, 50);

            // The figures live in a strip under the header, so they are read
            // once and then stop competing with the tiles.
            var strip = new Rectangle(24, HeaderH, ClientSize.Width - 48, StripH);
            using (var b = new SolidBrush(Palette.Strip))
            using (var p = Draw.Round(strip, 8)) g.FillPath(b, p);
            using (var f = new Font("Segoe UI", 8.5f))
            using (var b = new SolidBrush(Palette.Dim))
            using (var sf = new StringFormat { LineAlignment = StringAlignment.Center,
                                               Trimming = StringTrimming.EllipsisCharacter,
                                               FormatFlags = StringFormatFlags.NoWrap })
                g.DrawString(stripLeft, f, b,
                    new RectangleF(strip.X + 14, strip.Y, strip.Width * 0.62f, strip.Height), sf);
            using (var f = new Font("Segoe UI", 8.5f))
            using (var b = new SolidBrush(Palette.Faint))
            using (var sf = new StringFormat { LineAlignment = StringAlignment.Center,
                                               Alignment = StringAlignment.Far,
                                               Trimming = StringTrimming.EllipsisCharacter,
                                               FormatFlags = StringFormatFlags.NoWrap })
                g.DrawString(stripRight, f, b,
                    new RectangleF(strip.X + strip.Width * 0.62f, strip.Y,
                                   strip.Width * 0.38f - 14, strip.Height), sf);
        }

        // The figures strip sits under the header; the tiles are sized to their
        // content rather than stretched to fill the window, and the console only
        // takes room once something has written to it.
        const int HeaderH = 84, StripH = 30, TileH = 118, HeroH = 248;

        protected override void OnResize(EventArgs e)
        {
            base.OnResize(e);
            int pad = 24, gap = 12;
            int w = ClientSize.Width - pad * 2;
            int top = HeaderH + StripH + 14;

            bool narrow = ClientSize.Width < 860;
            var rest = new[] { runtime, choose, preload, settings, verify, pagef, logs, refresh };
            int cols = narrow ? 2 : 4;
            int rows = (int)Math.Ceiling(rest.Length / (double)cols);
            int bottom;

            if (narrow)
            {
                play.SetBounds(pad, top, w, 128);
                int gy = top + 128 + gap;
                int tw = (w - gap) / 2;
                for (int i = 0; i < rest.Length; i++)
                    rest[i].SetBounds(pad + (i % 2) * (tw + gap), gy + (i / 2) * (TileH + gap), tw, TileH);
                bottom = gy + rows * (TileH + gap);
            }
            else
            {
                // The hero spans the grid's full height, so adding a tile grows
                // both together instead of leaving a gap beside the hero.
                int heroW = (int)Math.Round(w * 0.26);
                int heroH = TileH * rows + gap * (rows - 1);
                play.SetBounds(pad, top, heroW, heroH);
                int gx = pad + heroW + gap;
                int tw = (w - heroW - gap - gap * (cols - 1)) / cols;
                for (int i = 0; i < rest.Length; i++)
                    rest[i].SetBounds(gx + (i % cols) * (tw + gap), top + (i / cols) * (TileH + gap), tw, TileH);
                bottom = top + heroH + gap;
            }

            // The bar takes its room above the console while a preload runs.
            if (bar.Visible)
            {
                bar.SetBounds(pad, bottom, w, bar.Height);
                bottom += bar.Height + gap;
            }
            if (live.Visible)
            {
                live.SetBounds(pad, bottom, w, live.Height);
                bottom += live.Height + gap;
            }
            int left = ClientSize.Height - bottom - pad;
            output.Visible = output.TextLength > 0 && left > 60;
            if (output.Visible) output.SetBounds(pad, bottom, w, left);
            Invalidate();
        }

        void Refresh2()
        {
            status = Status.Read(layout);

            bool commitOk = status.CommitLimitMb >= Status.CommitWanted;
            bool ready = status.ProfileFound && status.RuntimeFound && layout.Game != null;

            // The hero says the next thing to do, in order, so a first run reads
            // as a short checklist rather than an error.
            play.Sub = !status.ProfileFound ? "profile\\launch-wave64.ps1 is missing beside this program"
                     : !status.RuntimeFound ? "Step 1 of 3: choose an engine"
                     : layout.Game == null  ? "Step 2 of 3: choose the folder holding your copy"
                     : status.PipelinesBuilt < 1000 ? "Step 3 of 3: build pipelines, or press Play and accept the stalls"
                     : game != null         ? "Closes the game"
                     : running != null      ? "Busy"
                     : Settings.Get("LastSession") ?? (opts.SeriesX ? "Series X" : "Series S") + " profile  \u00b7  " +
                       (status.PipelinesStale ? "first start prepares pipelines" : "pipelines ready");
            play.Title = game != null ? "Stop" : "Play";

            runtime.Sub = layout.Runtime == null
                ? "Not set \u2014 installed separately, see the README"
                : Paths.EngineLabel(layout.Runtime);

            preload.Sub = status.PipelinesStale ? "Driver or engine changed: needed"
                : status.PipelinesBuilt > 0
                ? status.PipelinesBuilt.ToString("N0") + " built, " +
                  (status.PipelinesRefused == 0 ? "none refused" : status.PipelinesRefused.ToString("N0") + " refused")
                : "Nothing built yet";
            choose.Sub = layout.Game == null ? "No copy set" : Shorten(layout.Game, 30);
            verify.Sub = "Build identity and required files";
            pagef.Sub  = commitOk ? "Commit limit clears 52 GB" : "Under 52 GB \u2014 fix this first";
            logs.Sub   = "Runs and memory samples";
            refresh.Sub = "Read the figures again";
            settings.Sub = opts.Summary();
            settings.Enabled = running == null;

            play.Enabled    = game != null || (ready && running == null);
            preload.Enabled = ready && running == null;
            runtime.Enabled = running == null;
            verify.Enabled  = status.RuntimeFound && layout.Game != null && running == null;
            choose.Enabled  = running == null;

            stripLeft = string.Format(
                "Commit {0}  \u00b7  RAM {1}  \u00b7  Card {2}  \u00b7  Cache disk {3} GB free",
                status.CommitLimitMb > 0 ? status.CommitLimitMb.ToString("N0") + " MB" : "unknown",
                status.RamMb.ToString("N0") + " MB",
                status.CardMb > 0 ? status.CardMb.ToString("N0") + " MB" : "unknown",
                (status.CacheFreeMb / 1024).ToString("N0"));
            stripRight = layout.Runtime == null ? "no runtime" : Shorten(layout.Runtime, 40);

            pagef.FigureColor = commitOk ? Palette.Ok : Palette.Warn;
            Invalidate();
        }

        static string Shorten(string path, int max)
        {
            if (string.IsNullOrEmpty(path) || path.Length <= max) return path ?? "";
            return path.Substring(0, 10) + "\u2026" + path.Substring(path.Length - (max - 11));
        }

        // ScarlettPort is installed separately: this profile configures its
        // runtime, it does not contain one. Without a picker the only way to
        // point at it was an environment variable, which is not something to
        // put in front of someone who just downloaded a zip.
        void ChooseRuntime()
        {
            var menu = new ContextMenuStrip { ShowImageMargin = false };
            foreach (var dir in layout.Engines())
            {
                var d = dir;
                bool used = string.Equals(d, layout.Runtime, StringComparison.OrdinalIgnoreCase);
                menu.Items.Add((used ? "\u2022 " : "   ") + Paths.EngineLabel(d) + "   \u2014   " + d,
                               null, (s, e) => UseEngine(d));
            }
            if (menu.Items.Count > 0) menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add("   Another folder\u2026", null, (s, e) => BrowseRuntime());
            menu.Show(runtime, new Point(0, runtime.Height));
        }

        void UseEngine(string dir)
        {
            Settings.ScarlettDir = dir;
            layout.Runtime = dir;
            Append("engine set to " + Paths.EngineLabel(dir) + " at " + dir);
            Refresh2();
        }

        void Play()
        {
            var exe = Paths.EngineExe(layout.Runtime);
            if (running != null || exe == null) return;
            Run("-ScarlettDir \"" + layout.Runtime + "\" " + opts.Switches());
            if (running == null) return;
            game = new Game(exe);
            closeAsked = DateTime.MaxValue;
            live.Game = game; live.Visible = true;
            watch.Start();
            OnResize(EventArgs.Empty);
            Refresh2();
        }

        void WatchTick()
        {
            if (game == null) return;
            game.Sample();
            live.Invalidate();
            if ((DateTime.UtcNow - closeAsked).TotalSeconds > 15)
            {
                closeAsked = DateTime.MaxValue;
                if (MessageBox.Show(this, "The game has not closed. End it now?", "wave64",
                        MessageBoxButtons.YesNo, MessageBoxIcon.Question) == DialogResult.Yes && game != null)
                    game.Kill();
            }
        }

        void StopGame()
        {
            if (MessageBox.Show(this, "Close the game? Anything it has not saved is lost.", "wave64",
                    MessageBoxButtons.OKCancel, MessageBoxIcon.Question) != DialogResult.OK || game == null) return;
            // Its own way out first; ended only if that goes unanswered.
            if (game.AskToClose()) { closeAsked = DateTime.UtcNow; Append("asked the game to close"); }
            else if (game.Found) game.Kill();
            else Append("the engine has not started yet; try again in a moment");
        }

        void GameEnded()
        {
            if (game == null) return;
            watch.Stop();
            var line = game.Summary();
            if (line != null) { Settings.Set("LastSession", "Last: " + line); Append("session: " + line); }
            game = null;
            live.Visible = false; live.Game = null;
            OnResize(EventArgs.Empty);
        }

        void BrowseRuntime()
        {
            using (var d = new FolderBrowserDialog())
            {
                d.Description = "Pick the folder of an engine: wave64 X, foxhound, AnyXboxX, LARP, longroad, ScarlettPort, XCL.";
                d.ShowNewFolderButton = false;
                if (layout.Runtime != null) d.SelectedPath = layout.Runtime;
                if (d.ShowDialog(this) != DialogResult.OK) return;

                var found = Paths.RuntimeName(d.SelectedPath);
                if (found == null)
                {
                    MessageBox.Show(this,
                        "No engine this launcher knows is in that folder.\r\n\r\n" + d.SelectedPath +
                        "\r\n\r\nPick the folder holding victory.exe, larp.exe, longroad.exe or scarlett.exe, " +
                        "or the project's own folder if you built it.",
                        "wave64", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    return;
                }
                UseEngine(d.SelectedPath);
            }
        }

        void Choose()
        {
            using (var d = new FolderBrowserDialog())
            {
                d.Description = "Pick the folder holding " + Paths.TitleExe + ".";
                d.ShowNewFolderButton = false;
                if (layout.Game != null) d.SelectedPath = layout.Game;
                if (d.ShowDialog(this) != DialogResult.OK) return;

                if (!Paths.HasTitle(d.SelectedPath))
                {
                    MessageBox.Show(this,
                        Paths.TitleExe + " is not in that folder.\r\n\r\n" + d.SelectedPath +
                        "\r\n\r\nPick the folder that holds the executable itself, not the one above it.",
                        "wave64", MessageBoxButtons.OK, MessageBoxIcon.Warning);
                    return;
                }
                Settings.GameDir = d.SelectedPath;
                layout.Game = d.SelectedPath;
                Append("copy set to " + d.SelectedPath);
                Refresh2();
            }
        }

        // The runtime identifies the build by the BLAKE3 of the executable and
        // checks the package's required files. `run` without --execute does both
        // and stops, so this surfaces the runtime's own verdict instead of
        // reimplementing a check beside it.
        //
        // Not covered: the archive integrity scan (an RPF9 header on every
        // archive, which catches blocks zeroed by an interrupted download) only
        // runs on a real start.
        void Verify()
        {
            if (layout.Runtime == null || layout.Game == null) return;
            var vic = Paths.EngineExe(layout.Runtime);
            if (vic == null) { Append("no engine found in " + layout.Runtime); return; }

            output.Clear();
            Append("Verifying " + layout.Game);
            Append("(build identity and required files; archive integrity is only checked on a real start)");
            Append("");
            var psi = Base(vic, "run \"" + Path.Combine(layout.Game, Paths.TitleExe) + "\"", layout.Runtime);
            Start(psi, code => code == 0
                ? "--- the runtime raised nothing ---"
                : "--- the runtime reported a problem (exit " + code + "); read the lines above ---");
        }

        void Run(string args)
        {
            if (running != null || !status.ProfileFound) return;
            output.Clear();
            var a = "-NoProfile -ExecutionPolicy Bypass -File \"" + layout.Profile + "\""
                  + (layout.Game != null ? " -GameDir \"" + layout.Game + "\"" : "")
                  + " " + args;
            var psi = Base("powershell.exe", a, Path.GetDirectoryName(layout.Profile));
            Start(psi, code => "--- exited with code " + code + " ---");
        }

        ProcessStartInfo Base(string file, string args, string cwd)
        {
            var psi = new ProcessStartInfo
            {
                FileName = file,
                Arguments = args,
                UseShellExecute = false,
                CreateNoWindow = true,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                WorkingDirectory = cwd,
                StandardOutputEncoding = Encoding.UTF8,
                StandardErrorEncoding = Encoding.UTF8,
            };
            if (layout.Runtime != null) psi.EnvironmentVariables["SCARLETT_DIR"] = layout.Runtime;
            if (layout.Game != null) psi.EnvironmentVariables["SCARLETT_GAME_DIR"] = layout.Game;
            if (!string.IsNullOrEmpty(layout.Cache)) psi.EnvironmentVariables["SCARLETT_CACHE_DIR"] = layout.Cache;
            return psi;
        }

        void Start(ProcessStartInfo psi, Func<int, string> ending)
        {
            var p = new Process { StartInfo = psi, EnableRaisingEvents = true };
            p.OutputDataReceived += (s, e) => Append(e.Data);
            p.ErrorDataReceived  += (s, e) => Append(e.Data);
            p.Exited += (s, e) => BeginInvoke((Action)(() =>
            {
                Append("");
                Append(ending(p.ExitCode));
                running = null;
                GameEnded();
                if (preloading) { preloading = false; tick.Stop(); bar.Visible = false; OnResize(EventArgs.Empty); }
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


        // The ledger the preload appends a line to per pipeline built.
        int DoneCount()
        {
            try
            {
                var f = Path.Combine(layout.Cache, @"pipelines\warm-done.txt");
                if (!File.Exists(f)) return 0;
                int n = 0;
                using (var r = new StreamReader(f)) while (r.ReadLine() != null) n++;
                return n;
            }
            catch { return 0; }
        }

        // The runtime announces the size of the job on one line, for example
        // "88569 pipelines known, 83549 made before (...), 0 bad; 5020 to make".
        // Taking the figure from it beats counting the book ourselves.
        void ReadTotal(string line)
        {
            if (preTotal > 0 || line == null) return;
            var m = System.Text.RegularExpressions.Regex.Match(line, @"(\d+)\s+to make");
            if (!m.Success)
                m = System.Text.RegularExpressions.Regex.Match(line, @"(\d+)\s+pipelines known");
            int n;
            if (m.Success && int.TryParse(m.Groups[1].Value, out n) && n > 0)
            {
                preTotal = m.Groups[0].Value.Contains("known") ? n : preBase + n;
                preStart = DateTime.UtcNow;      // the clock starts when the work does
                preSamples.Clear();
            }
        }

        void PreloadTick()
        {
            if (!preloading) return;
            int done = DoneCount();
            var now = DateTime.UtcNow;
            preSamples.Add(new KeyValuePair<DateTime, int>(now, done));
            // A sliding window, so the estimate follows the rate as it changes
            // instead of averaging a fast first pass into a slow remainder.
            while (preSamples.Count > 2 && (now - preSamples[0].Key).TotalSeconds > 120)
                preSamples.RemoveAt(0);

            string left = "estimating the time left…";
            if (preSamples.Count >= 5)
            {
                var a = preSamples[0];
                double secs = (now - a.Key).TotalSeconds;
                double rate = secs > 0 ? (done - a.Value) / secs : 0;      // per second
                if (rate > 0.01 && preTotal > done)
                {
                    var eta = TimeSpan.FromSeconds((preTotal - done) / rate);
                    left = eta.TotalMinutes >= 90
                         ? string.Format("about {0:0.#} h left", eta.TotalHours)
                         : eta.TotalMinutes >= 1.5
                           ? string.Format("about {0:0} min left", eta.TotalMinutes)
                           : "less than two minutes left";
                    left += string.Format("  ·  {0:0} a second", rate);
                }
                else if (rate <= 0.01) left = "no pipeline finished in the last two minutes";
            }

            var ran = now - preStart;
            if (preTotal > done && preTotal > 0)
            {
                bar.Fraction = (double)(done - preBase) / Math.Max(1, preTotal - preBase);
                bar.Line = string.Format("{0:N0} of {1:N0} built  ·  {2:0}%  ·  {3:0} min elapsed  ·  {4}",
                    done, preTotal, bar.Fraction * 100, ran.TotalMinutes, left);
            }
            else
            {
                bar.Fraction = -1;
                bar.Line = string.Format("{0:N0} built  ·  {1:0} min elapsed  ·  waiting for the job size",
                    done, ran.TotalMinutes);
            }
            bar.Invalidate();
        }

        void Append(string line)
        {
            if (line == null) return;
            if (output.InvokeRequired) { output.BeginInvoke((Action)(() => Append(line))); return; }
            if (preloading) ReadTotal(line);
            bool first = output.TextLength == 0;
            output.AppendText(line + Environment.NewLine);
            if (first) OnResize(EventArgs.Empty);   // the console only takes room once it has something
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
            if (MessageBox.Show(this,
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
                if (MessageBox.Show(this, game != null ? "The game is still running. Close the launcher anyway? The game stays open." : "Something is still running. Close anyway?", "wave64",
                        MessageBoxButtons.YesNo, MessageBoxIcon.Question) != DialogResult.Yes)
                { e.Cancel = true; return; }
            }
            base.OnFormClosing(e);
        }

        [STAThread]
        static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            // --no-boot skips the boot screen, for anyone starting this from a
            // script or who simply does not want it.
            bool boot = true;
            foreach (var a in args)
                if (a.Equals("--no-boot", StringComparison.OrdinalIgnoreCase)) boot = false;
            if (boot)
                using (var b = new BootScreen())
                    b.ShowDialog();
            Application.Run(new Shell());
        }
    }
}
