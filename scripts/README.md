# The scripts

Four tools. **The first one is not specific to this project or to any one
game** — it works on any game folder on Windows — so it is documented here on
its own rather than buried in the main README.

---

## `stream-on-nvme.ps1` — move a game's hot folders to a fast drive

For the common case: a game of 100 GB or more sits on a mechanical drive
because the SSD is too small for it, and it stutters while streaming. This
moves only the folders that are actually read during play onto the fast drive
and links them back with NTFS directory junctions, so the game, its launcher
and its updater all still see one folder in one place.

```powershell
# what it would do, and nothing else
.\stream-on-nvme.ps1 -GameDir 'D:\games\SomeGame' -Folders @('data','pack') -WhatIf

# do it
.\stream-on-nvme.ps1 -GameDir 'D:\games\SomeGame' -Folders @('data','pack')

# put it back
.\stream-on-nvme.ps1 -GameDir 'D:\games\SomeGame' -Undo
```

| Parameter | |
|---|---|
| `-GameDir` | the game folder |
| `-Folders` | which folders to move. Pass a PowerShell array: `@('data','pack')` |
| `-To` | where to put them. Defaults to `<fastest drive>\scarlett-stream` |
| `-Undo` | move everything back and remove the links |
| `-WhatIf` | print the plan and change nothing |

What it does not do, on purpose:

- **It verifies before it deletes.** File counts and byte sums are compared on
  both sides, and the originals are removed only if both match.
- **Directory junctions need no administrator**, and work across drives. Files
  at the root of the game folder need a *file* symbolic link, which does need
  administrator or Windows Developer Mode; the script probes for that and says
  so rather than failing halfway.
- **It leaves room on the target.** 40 GB, because a drive filled to the brim
  is slower and because this project keeps its own cache there.
- `-Undo` deletes the link itself, never recursing through it, so the real
  files cannot be removed by mistake.

Why it is worth doing at all, measured on the machine in
[MEASUREMENTS.md](../MEASUREMENTS.md): random 64 KiB reads ran at **128 IOPS**
on a 7,200 rpm drive against **1,566** on an NVMe, and the folder carrying
59.3% of one title's reads went from 23.97 ms a request to **2.55 ms**.

Pick the folders with the next script, or with any tool that shows what a
process reads — Sysinternals Process Monitor does it for any game.

---

## `read-stream-log.ps1` — what a title reads, and how slowly

ScarlettPort-specific: it parses the TSV that `SCARLETT_DSTORAGE_LOG` writes
(`-StreamLog` in the profile). Groups requests by folder and reports GiB, count,
share and **ms per request**, which is the figure that separates one drive from
another. Splits the wait into the title's own pacing and this runtime's queue.

```powershell
.\read-stream-log.ps1 -Path ..\profile\logs\run-….stream.tsv
```

It opens the file with sharing, so a running game's log can be read as it grows.

## `read-captures.ps1` — which captured frames to open

Sorts PNGs by size per frame (a crude detail proxy) and by how much each
differs from the one before (a flicker proxy), and names the handful worth
opening. It does not decide whether a frame is right.

A warning from experience: `-CaptureWindow`'s third number is a **frame count,
not seconds**. One run here wrote 1,417 files and 2.5 GB.

## `check.ps1` — does this machine meet the requirements

Writes a report of what is present and what is missing.
