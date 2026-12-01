# Changelog

All notable changes to this profile. Dates are ISO. Figures marked *(here)* were
measured on the single machine described in the README; figures marked
*(upstream)* are quoted from another project on its own hardware.

## 0.1.0 — 2026-12-01

First release. One machine, one run per figure, no A/B repeats.

### Added

- `patches/0001-file-backed-physical-pages-on-windows.patch` — lifts the Wine
  gate on `SCARLETT_FILE_BACKED_PAGES=1` so the title's physical-page sections
  can be backed by sparse files on Windows, keeping them off the Windows commit
  limit. The page pool held 3,977 MB of commit with 0 MB resident before *(here)*.
- Worker pools 12/8/6 from 16 logical CPUs, taken from AnyXboxX `BIG_POOLS`.
  8/6/4 → 19.6 fps median, 12/8/6 → 23.8 *(upstream, i7-13700KF)*. Not verified
  here.
- `SCARLETT_VRAM_BUDGET_MB`, which nothing set before, so nothing capped the
  card.
- `SCARLETT_FETCH_CHECK=1`, which upstream's own `PERFORMANCE_FINDINGS.md` asks
  for next to `SCARLETT_RELAY_COPY=1` ("48 ms of a 120 ms frame"). Not measured
  here.
- The 12 settings from `scarlett play`'s table that `play::offline_defaults()`
  applies to `shaders`, `warm` and `preload` but **not** to `run`, so the
  shaders were built with settings the run did not have.
- A preflight that sizes the texture cap from the machine's real commit limit
  instead of a fixed number.
- `-Preload` (build every known pipeline out of process), `-NoLaunch`,
  `-Measure`, `-ThinThreads`, `-FillTitle`, `-GameDir`, `-CacheDir`.
- A memory monitor writing `logs/memory-*.csv` while playing, and a post-run
  verdict that names the commit floor when pipelines were refused.
- A shader-cache fingerprint over the 15 settings that key the cache, so a
  settings change forces a rebuild instead of silently mismatching.

### Fixed

- `configure-pagefile.ps1` deleted every page file **before** creating the new
  one, and used `([WMIClass]'Win32_PageFileSetting').CreateInstance()`, which
  returns a generic failure on Windows 11 build 26300. That combination left
  this machine with no page file configured at all. It now writes first,
  verifies, and only then removes the others.
- Run logs were written with PowerShell `*>`, which produces UTF-16LE: `grep`,
  `Select-String -Pattern` and every other reader match nothing, so a full log
  reads as empty. Now `Start-Process` with OS-level redirection, UTF-8, split
  into `.log` and `.err.log`.
- No title path is baked into the scripts any more.

### Removed

- Seven `VICTORY_*` variables. The engine reads `SCARLETT_*` only;
  `grep -r 'VICTORY_' engine/**/*.rs` returns nothing.
- `SCARLETT_SHADER_LOOP_LIMIT`. In this engine it is a `diagnostics` switch
  defaulting to 2^20; forcing a low value truncates every translated loop.
- `SCARLETT_PIPELINE_WAIT_MS=8`. The default is 500, not 0.
- `SCARLETT_SAMPLED_EVICT=1` and `SCARLETT_LEVELS_ON_DEMAND=1`, which upstream's
  tuned table sets to 0 after foliage flicker.

### Checked and rejected

Recorded so nobody spends a run on them again:

- `SCARLETT_WAVE_WIDE=1` — pointless on RDNA 2. `host wave lanes min=32 max=64`:
  wave64 programs already translate natively. The "64-lane programs run as two
  32-lane halves" penalty is NVIDIA's.
- `SCARLETT_BVH_BUILDER=1` (ray tracing) — upstream marks it "still makes stray
  writes", and the AMD-first fork that shipped it reported 1.1–1.3 fps.
- `SCARLETT_SHADER_OPT` — already on by default (447, every pass but `WIDE`).
- FSR 3 frame generation — needs DLSS, so it does not run on Radeon.
