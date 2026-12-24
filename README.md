<div align="center">

<img src="assets/boot.svg" alt="wave64" width="420">

<img src="assets/where-the-time-goes.svg" alt="Streaming latency per folder on NVMe against a mechanical drive, and the graphics card's share of a frame against the host's" width="820">

**Runs an Xbox Series title on a Radeon PC without the memory wall.**

[![licence](https://img.shields.io/badge/licence-GPL--3.0--or--later-blue)](LICENSE)
[![platform](https://img.shields.io/badge/platform-Windows%2010%2F11%20x64-lightgrey)](#hardware)
[![gpu](https://img.shields.io/badge/GPU-AMD%20RDNA%202%20or%20newer-ED1C24)](#hardware)
[![measured](https://img.shields.io/badge/pipelines_refused-1402_to_0-4EC16F)](#what-it-does-in-numbers)

<p align="center">
  <a href="#quick-start"><b>Quick start</b></a> &nbsp;·&nbsp;
  <a href="#how-the-pieces-fit">How it fits</a> &nbsp;·&nbsp;
  <a href="MEASUREMENTS.md">Measurements</a> &nbsp;·&nbsp;
  <a href="#software-to-install">Install</a> &nbsp;·&nbsp;
  <a href="#use">Switches</a> &nbsp;·&nbsp;
  <a href="#the-ceiling">The ceiling</a> &nbsp;·&nbsp;
  <a href="#does-this-work-on-nvidia">NVIDIA</a>
</p>

</div>

---

Every surviving project in this space is tuned for NVIDIA. wave64 is the AMD
side: a **game launcher**, a tuned profile behind its Play button, and an engine
of its own, **wave64 X**, a fork of foxhound 0.8.3. Native wave64, a page pool that stays off the Windows commit limit,
worker pools sized for the card, and a window that asks for what it needs
instead of naming environment variables.

### One piece of this is useful without the rest

[`scripts/stream-on-nvme.ps1`](scripts/README.md#stream-on-nvmeps1--move-a-games-hot-folders-to-a-fast-drive)
is not specific to this project or to any one game. If a game of 100 GB or more
sits on a mechanical drive because the SSD is too small, it moves only the
folders that are read during play onto the fast drive and links them back with
NTFS junctions, so the game, its launcher and its updater still see one folder
in one place. It verifies counts and byte sums before removing anything, and
`-Undo` reverses it.

That was the single biggest cause of the stutter here: **128 IOPS on the
mechanical drive against 1,566 on the NVMe**, and the folder carrying 59.3% of
reads went from 23.97 ms a request to 2.55 ms. The other three scripts are
documented in [scripts/README.md](scripts/README.md).

**Every number in this repository comes from a run, and says which switch
produced it.** They are collected on one page, [MEASUREMENTS.md](MEASUREMENTS.md),
so a figure can be linked to and a reading repeated. That page also lists the
switches that turned out to do nothing, and the four claims made here that were
later found wrong — because a project in this space is worth no more than the
figures it will let you check.

> [!NOTE]
> **Measured, not estimated.** Every figure below was taken on one machine.
> Where a number comes from another project it says so and names their
> hardware. Where something was not measured, it says that too.

### The launcher

`launcher\wave64.exe` finds the engine and the game, starts them, and stays
with them:

- **Engine** lists every engine it finds next to it (wave64 X, foxhound,
  AnyXboxX, LARP, longroad, ScarlettPort, XCL) and switches in one click. An
  engine in `engine\` beside the launcher is the one used unless another is picked.
- **While the game runs**: frame rate, frame time, RAM, CPU cores and play time,
  with the last three minutes drawn against the 30 fps line. The figures come
  from the game window's own caption and from Windows; nothing is injected.
- **Stop** asks the game to close, and offers to end it only if it does not.
- **After**: the session's median and slowest 5 %, from the world only, so a
  menu at 30 fps does not flatter it.

### wave64 X, the engine

Same switches and same `victory.exe` name as foxhound, so everything made for
foxhound works with it. What differs so far is one thing: the upload memory of
command lists is kept up to the peak recently in use, where foxhound keeps a
fixed 128 MiB on a 32 GB PC and makes the rest again all the time.
`VICTORY_SCRATCH_ADAPT=0` turns it off. Credits and licence (GPL-3.0) are
foxhound's and those of the projects it names.

## Project status

<!-- Structured for readers and for trackers that re-read this file. Figures
     are this project's own, on the machine named below. Numbers quoted from
     other projects appear further down and always name their hardware. -->

| | |
|---|---|
| **Stage** | In control — the open world loads and is playable |
| **Frame rate** | 14.4 fps median in the open world over 173 samples; 10th percentile 10.5, 90th 21.6, worst 1.4, best 28.7. 30 fps in menus and the intro, which is the title's own cap. |
| **Tested on** | AMD RX 6900 XT 16 GB · AMD Ryzen 7 5700G (8C/16T) · 32 GB RAM · Windows 11 26300 · title on a SATA hard disk, runtime cache on NVMe |
| **Family** | Launcher and profile are independent; the engine, wave64 X, is a fork of foxhound 0.8.3 |
| **Not reached** | 60 fps, which is unreachable on this hardware — see [The ceiling](#the-ceiling) |

## Quick start

```powershell
# 1. once, as Administrator, then reboot
.\profile\configure-pagefile.ps1

# 2. run the launcher and it asks for the rest
.\launcher\wave64.exe
```

The window asks for your ScarlettPort folder, then your copy, then offers to
build the pipelines. Every setting is on its **Settings** page, so nothing here
needs a command line after step 1.

## What it does, in numbers

One machine. Figures below are the aggregate of every cadence sample taken,
not the best run: an earlier version of this file quoted the most favourable
one and overstated three lines, which is recorded in the changelog.

### What was fixed

| | before | after |
|---|---|---|
| Host pipelines refused (`0x8007000E`) | **1,402** in one run | **0** in the last three runs |
| Windows commit limit | 39,784 MB | 81,768 MB |
| Process private bytes at peak | 26,634 MB | 20,762 MB |
| Draws dropped in one frame | 478, across 248 pipelines | 1 |
| Pipelines prebuilt, refused during preload | — | **88,578**, none refused |

The picture used to stay black and text came out missing because thousands of
pipelines were never built: free commit fell under the engine's compile floor
and every driver compile was refused. That is fixed. Between those two states
one run still refused 2 compute pipelines, under physical-RAM pressure rather
than commit; that was a second ceiling, addressed separately and not seen
since.

<div align="center">
  <img src="assets/ceiling.svg" alt="Free commit before and after, against the 4,096 MB floor the driver compiler checks" width="640">
</div>

### What the frame rate did

Open world, 254 samples before and 173 after, same machine, no A/B repeats.

| | before | after | |
|---|---|---|---|
| 10th percentile | 8.3 fps | **10.5 fps** | better by 27% |
| median | 15.6 fps | 14.4 fps | worse by 8% |
| 90th percentile | 24.4 fps | 21.6 fps | worse by 11% |
| worst sample | 1.5 fps | 1.4 fps | unchanged |
| frames over 100 ms, per sample | 7.6 | 7.0 | better by 8% |

**Read that as it is.** One line clearly improved: the 10th percentile, which
is the bad moments. The median and the 90th percentile went down slightly, the
worst sample did not move, and the count of long frames barely did. The routes
were not identical, so differences of this size are not conclusive either way.

What is not in doubt, because it is counted rather than sampled: pipelines
refused went from 1,402 to 0, and draws dropped in a frame from 478 to 1.

## If you have 16 GB of RAM

Measured here on a 32 GB machine, as a Series X, with the world streaming: the
process held **20,915 MB resident and 28,990 MB private**, and the system was
down to **360 MB of 32,616 MB free**. Where it goes:

| what | size |
|---|---|
| the layer’s own heap at host addresses (private) | **23,745 MB** |
| host copies of the title’s memory, in 4,105 copies | 4,692 MB |
| the title’s own memory | 4,830 MB private + 11,043 MB mapped |
| shader containers (19,114 of them) and translated shaders | 305 MB |

None of that fits in 16 GB. A 16 GB machine needs different answers, not the
same ones turned down a little, so the profile picks a different set below 24 GB
of installed RAM — automatically, because someone with 16 GB should not have to
know to ask.

| change | why, with the figure behind it |
|---|---|
| Series S instead of Series X | a Series X asks for about 6 GB more. Late scenery beats a machine that swaps. `-SeriesX` overrides it |
| `SCARLETT_LOWSPEC_ADAPTIVE=1` | lets the engine give back buffers it made ahead. Opt-in and off upstream; its own note is that only idle, never-issued buffers are affected and the original path is unchanged, so it costs nothing until memory is tight. It fires under 2 GiB free physical or 1 GiB free commit — the measured run sat at 360 MB free with this off |
| a quarter of RAM kept resident, not half | `-KeepRamGb` sets a **minimum** working set, so Windows is told to stop trimming that much. On 32 GB, 16 GB resident leaves the system room; on 16 GB, 8 GB resident plus the layer's heap is the whole machine |

Two things were already proportional to installed RAM and needed no change: the
host texture cap is a sixth of RAM (5,436 MB here, 2,730 MB on 16 GB), and the
card budget is derived from the card.

**What this does not do.** It does not make the title fit in 16 GB. The layer’s
23.7 GB heap is the floor, and most of it is not a cache that can be shrunk —
it is the driver’s system-memory backing for what is resident on the card, plus
7,906 MB the run reports as unnamed private bytes. The low-RAM profile stops
the machine from being driven into swap by the profile’s own choices. It is not
a claim that 16 GB is enough, and it has no after-run behind it yet.

## The streaming source, which turned out to be the biggest single cause

A title built for a Series X expects its streaming source to answer like the
console's: an NVMe drive behind hardware decompression, about 2.4 GB/s raw. It
has no way to ask what it is really reading from. It requests the next piece of
terrain on a schedule, and if the piece does not arrive on time it draws what it
has — scenery at the wrong level of detail, or a character as untextured
polygons until the texture lands.

On the machine here the title was reading from a 7,200 rpm drive. Measured with
random 64 KiB reads, the pattern the streaming database is read with:

| source | random 64 KiB | requests a second |
|---|---|---|
| WDC WD4003FZEX, 7,200 rpm | 8.0 MB/s | **128** |
| ADATA LEGEND 800, NVMe | 97.9 MB/s | **1,566** |
| Xbox Series X, for reference | ~2,400 MB/s | — |

A factor of **12 in requests served per second**, and the request rate is what
matters: the engine's DirectStorage layer opens one file handle per worker and
asks for many small pieces at once.

### What the title actually reads

Read out of a run's log, not guessed. Of 81 distinct files opened, every one
was under two folders:

| folder | size | what is in it |
|---|---|---|
| `data\ttdb\terrain` | 24.0 GiB | the terrain database |
| `data\ttdb\maps` | 13.3 GiB | the map database |
| `data\ttdb\props` | 5.7 GiB | props |
| `data\ttdb\peds` | 5.5 GiB | characters |
| `data\ttdb\*` (rest) | 8.3 GiB | interiors, weapons, vehicles, UI, VFX, lighting |
| `pack` | 29.8 GiB | the `.rpf` packages |
| **total** | **86.6 GiB** | in 67 files |

`levels.rpf` is 70.9 GiB and was **never opened** in the run. Neither was
`audio.rpf` (26.6 GiB) or `movies.rpf` (8.2 GiB). So the hot set is 86.6 GiB of
a 208.8 GiB title — it fits on a drive that the whole title would not.

### Moving it

`scripts/stream-on-nvme.ps1` moves those folders to the fastest solid-state
drive it finds and replaces each with a directory junction, so the game folder
reads exactly as before to the title, to the runtime and to any checker. It
counts the files and sums the bytes on both sides before it removes anything,
and `-Undo` reverses it.

```powershell
scripts\stream-on-nvme.ps1 -GameDir D:\path\to\title -WhatIf
```

It moves files and makes links. It does not read, copy or alter the contents of
any game file.

It leaves 40 GB free on the target and refuses the move otherwise. That number
is not arbitrary: the profile keeps its cache on the same fast drive by default
and switches the file-backed page pool **off** below 24 GB free there, and that
pool is what keeps the title's pages off the Windows commit limit. Filling the
drive past that point would trade a streaming problem for a commit problem —
the problem this repository exists to solve. On the machine here, 169.1 GB free
less 86.6 GB moved leaves 82.5 GB, so the pool stays on.

### Why not just load it all before a cutscene

Because that is not what the console does, and doing it would trade one problem
for a worse one: a loading screen in front of every scene. The console has no
preload step — it streams on demand and the source keeps up. Reproducing the
method means making the source keep up, not pre-reading the world. That is the
whole of this change.

### The console the title thinks it is on

A second thing the run's log settled: the title was being told it was a
**Series S**. The console is not a cosmetic setting — the title picks its
resolution and its memory budgets from it. As a Series S it is given 7,776 MiB
in one range; as a Series X, 10 GiB GPU-optimal plus 3.5 GiB standard. Given
less, it streams harder to stay inside it, which is the behaviour being
complained about.

A Series X is now the default, with `-SeriesS` to go back. The run that was
measured was committing 25.1 GB against a commit limit of 81.8 GB here, so the
roughly 6 GB more has room; on a machine with a small pagefile, turn it off.

**Not yet measured.** Both changes are reasoned from the figures above, not
from an after-run. The drive numbers are measured; the effect on the flicker is
not.

## Flickering scenery: what is on, and what is not known

Scenery that flickers or pops in at low detail is the most-reported complaint
about this kind of port, so here is the state of it, including the part that is
not settled.

**On, with a reason.** `SCARLETT_TABLED_REREAD=1`. Upstream's own comment calls
leaving it off *"a candidate of the flicker at scene loads"*. Off, a descriptor
slot leaves the texture queue only at its first table read of a frame, so a
shader picking that slot by index sees what the draw made rather than what the
pass produces eight frames later. On, every table read takes the slot out. Its
dependency, the queue's marks, is on unless explicitly disabled. Also on by
default and left alone: `SCARLETT_BAKE_EXACT`, so a bake draw sees textures as
title memory has them at that moment.

**Changed on a hypothesis, and not yet measured.** The card budget was raised to
85% of the card once the pipeline library is warm, and spare blocks to 32, after
a log line showed the texture queue at `11265 MB in use - 1067 MB free` with
textures `uploaded again first_level=0`. The reasoning is that VRAM pressure
makes the keep-alive timeout scale down and textures get re-uploaded. **That has
not been confirmed.** A baseline exists — 91 queue-room samples across two runs,
406 re-uploads, 4.46 per sample, 906 to 1,606 MB mean free — and the comparison
run has not been completed, so no claim is made that the flicker is reduced.

<details>
<summary><b>Why El1xr's flicker fix does not apply here</b> (a negative result, so nobody repeats it)</summary>

[El1xr](https://github.com/kylepelham/El1xr), the live continuation of AnyXboxX,
documents a measured flicker fix: `VICTORY_TABLE_NULL_ONCE`, which took a diner
background going dark for one frame every ~2 s — 12 to 19 times per run — down
to none, at no measured cost. That is a real result on their hardware.

It does not transfer. That switch only modifies `VICTORY_TABLE_DEFER`: a draw's
table leaves a texture's slot null while prepare threads make it ready, and the
fix is to do that only the first time a table meets that texture. ScarlettPort
has no table-defer mechanism at all — no `TABLE_DEFER`, no `TABLE_NULL`, no
flicker counter — so the bug their switch fixes cannot occur here, and there is
nothing to port. Their engine is VIctory; ScarlettPort is a separate runtime,
and this is a case where the two lines genuinely diverge rather than one being
behind.

Checked by reading both sources, not by assuming.
</details>

### On foxhound the mechanism is named in the source, with its own counts

ScarlettPort's side of this is the hypothesis above. foxhound's side is not a
hypothesis: it writes down both halves of the flicker and how many textures
each cost it. Read out of `victory-gpu` on 2026-12-08, with its own session
numbers quoted rather than restated.

**Half one: a slot that goes black while the title moves it.** From
`descriptor/host.rs`: *"a title that moves a texture in its streaming memory
unmaps it before it maps it again, and what was shown went black for the
pictures in between (session play-1125-0127: faces, books, posters and sleeves
for 0.3 to 2 s)"*. That is the complaint, in upstream's own words, down to the
objects. Two switches already answer it, **both already on the right setting by
default**, so the useful thing here is to say so and not touch them:

| Switch | Default | What the other value does |
|---|---|---|
| `VICTORY_TEXTURE_AWAY_MS` | `3000` | A slot found unmapped is kept 3 s before being given up, which covers the 0.3-2 s stall it measured. `0` gives it up at once -- the blinking itself |
| `VICTORY_GONE_NEUTRAL` | on | A given-up slot shows a grey stand-in of its kind and goes first in the queue when its memory returns. `=0` leaves a null view, and *"a null view reads black"* |

`-TextureAwayMs <n>` raises the first one for a title that stalls longer than
3 s. It is not lowered here and the run says so if you pass something under
foxhound's own 3000.

**Half two: host copies evicted, then uploaded again.** The eviction rule, from
`host.rs`, is a three-step line against the card budget: below the line less
2% of it, nothing goes for ten minutes; from there to 5% over the line,
anything idle 5 s goes; above that, 1.5 s. The cost of getting this wrong is
written down twice:

- session `play-1125-0203`: everything idle 2.5 s went from 75% of the budget
  on -- *"61,000 of them in the first 300 s ... of which 13,000 were made and
  uploaded again"*.
- session `play-1125-0127`: *"88,000 of them (31 GB) went after 5 s with 7 GB
  of the card free, and 24,700 (12 GB) had to be made and uploaded again"*.

A texture uploaded again is a texture that was not there when something looked
at it. That is the flicker, counted.

**So the lever is headroom, not a smaller budget.** Below the line nothing is
evicted at all for ten minutes. Anything that pushes card use over the line
turns ten minutes of retention into 1.5 seconds. This retroactively explains a
harm measured here earlier and recorded in
[MEASUREMENTS.md](MEASUREMENTS.md): `-CardBudgetMb 8192` produced *"no room,
new textures wait"*. It was not a coincidence -- shrinking the budget moves the
line down under the working set.

**And upstream's own advice does not fit this card.** The line, unset, is the
budget less the larger of 768 MB and a twentieth of it, floored at 90%. The
source note says 90% leaves *"1,020 MB of 10,200 ... unused while thousands of
textures wait (runs 170-174)"* and that *"94 gives the textures about that much
back"* -- correct on the 10 GB card it was written for. On the 16,368 MB card
here the unset line is already **95%**, so setting 94 would start eviction
**earlier**. `-TextureRoomPercent <n>` exists for cards where it helps, and it
computes and prints the default line for your card next to your value, saying
`later`, `EARLIER` or `at the same point`. Verified: `-TextureRoomPercent 94`
on this machine prints `unset it would be 95 percent of this 16368 MB card, so
this starts eviction EARLIER`.

Neither new option has been measured against a flicker count yet. The
mechanism and the defaults are from source; the before/after is not done.

## The forks: one engine under many names

Almost every build in this scene is the same engine renamed. The rename goes
all the way through — crates, binary, settings file, environment switches —
and it goes the same way every time, which is what makes one profile able to
drive all of them.

Checked against the builds [portwatch-vi.xyz](https://portwatch-vi.xyz)
ranks, on 2026-12-08:

| Build | Layer | Crates | Switches |
|---|---|---|---|
| ScarlettPort | `scarlett.exe` | `scarlett-core`, `scarlett-pe`, … | `SCARLETT_*` |
| foxhound, VIctory, `VIctory-xmem`, `ReVIctory`, `victory-bogdy` | `victory.exe` | `victory-*` | `VICTORY_*` |
| `larp-amd`, `MiniXS`, `ReVictory-RDNA3`, CNF | `larp.exe` | `larp-*` | `LARP_*` |
| `longroad` | `longroad.exe` | `longroad-*` | `LONGROAD_*` |

Two of them drop a marker file at the engine's root that names the family
outright: `.larp-root`, `.victory-root`. `victory-bogdy` keeps the whole
engine one level down, in `runtime\`.

### A fork this profile has never heard of

Rather than chase each new fork into a table, the script reads the name a
fork gave itself and builds everything from it. It looks for, in this order:

1. a `.<name>-root` marker file,
2. an `apps\<name>` folder — the workspace member that builds the layer,
3. a `<name>.example.toml` beside it,

then for the binary at `bin\<name>.exe`, `target\release\<name>.exe` or
`<name>.exe`, in the folder you gave and in `runtime\` below it. The switch
prefix is that same name, uppercased.

A runtime found this way is **never marked tuned**: no switch list has been
taken from it, so the translation says so and prints what it sent rather than
claiming a match. Tested here against three fixtures — a marker plus
`bin\larp.exe`, an engine under `runtime\` with `apps\victory`, and a bare
`longroad.example.toml` beside `longroad.exe` — and against a folder with
none of those, which it correctly refuses.

### A release zip, where the exe is all there is

The three names above are source-tree names. Someone who downloads a build's
release zip gets none of them: no marker file, no `apps\`, no
`*.example.toml` — just an exe, usually under `bin\`. So after those three
come to nothing, the script scans the folder itself, then `bin\`, then
`target\release\`, and in `runtime\` below each, for an exe whose name is not
a launcher or a redistributable (`launch`, `launcher`, `setup`, `install`,
`installer`, `unins000`, `crashpad_handler`, `vc_redist`, `dxsetup`,
`python`, `cargo`, `rustc` are skipped).

It acts only when **exactly one** candidate is left. Two exes and it stops:
there is no way to tell from a file name which one is the layer, and sending
53 environment variables to the wrong process is worse than refusing.

That exe's own name becomes the switch prefix, because in every fork read so
far the layer's name and its switch prefix are the same word — `scarlett.exe`
with `SCARLETT_*`, `victory.exe` with `VICTORY_*`, `larp.exe` with `LARP_*`,
`longroad.exe` with `LONGROAD_*`. That is a convention, not a guarantee: a
fork that renamed its exe and kept the old switch names would be read wrong.
`-EnvPrefix VICTORY` forces the prefix when that happens, and the run says so
in a yellow line rather than silently.

### How far that reaches

PortWatch's lab page linked **63 GitHub repositories** on 2026-12-08. Four
exe names cover the ones whose source has been read here; the rest are repo
renames of the same four layers, and the detection above does not need to
know their names at all. What it does **not** cover, and cannot:

- **TuxBox** builds DLLs, not a launcher — there is no process to hand
  switches to.
- **`gamescope`** (ValveSoftware) is a Wayland compositor, linked as a
  dependency of the Linux builds. Nothing in this profile applies to it.
- **VKtory**, **`LINUX-NVIDIA-VI`** and the other Linux builds: the profile
  sets a Windows page file, a Windows working set and Windows large pages.
  The switch translation would still work; none of the tuning around it
  would.
- **Gimmzy** ships only through a Discord server. Nothing to point the
  script at from here.
- Anything whose folder holds two plausible exes, by the rule above.

Point the script at any of the others with `-ScarlettDir <folder>`. It is
still marked untuned, and still prints what it sent.

### Tuning larp: what can be carried over, and what cannot

A first larp run through this profile delivered **5 of the 71 settings it
computes**. The other 66 are not among larp's 188 switches, and they are the
ones that matter here: `TEXTURE_SOFT_MB`, `VRAM_BUDGET_MB`, `SPARE_BLOCKS`,
`GPU_DETILE`, `MEM_SUBPAGE`, the thread counts, the whole memory and
streaming side. Name-matching them to larp switches that merely start the
same way — `GPU_DETILE` to `GPU_TIMING`, `TEXTURE_SOFT_MB` to
`TEXTURE_DETAIL` — would be the kind of reasoning this repository keeps a
*what did not pay* section for. They are not wired.

What **is** wired is the one thing larp documents and the others do not:

| | |
|---|---|
| `-PipelineHoldDrawn` | larp's `pipeline_hold`, in its own words: *"What the first screen waits for: all (every shader the game made before) or **drawn** (only those drawn in earlier sessions: faster to the menu, the rest is built while you play)."* That is the same trade `warm --used` turned out to be worth on foxhound — 2,079 pipelines in 183 s against hours for all 83,558. larp defaults to `all`; this does not change its default, it only lets you ask for the other. Untested here |
| `-StreamBudgetMb <n>` | larp takes the streaming budget on its command line, `--stream-budget`, and its own `options.ini` names the console's figures while doing so: *"a number lower than the game's own (**6236 as a Series X**, 3977 as a Series S)"*. That is the only place in any of these projects where the console's streaming budget is written down. The script says which side of those two figures your number falls on, and refuses to pretend on a runtime that has no such argument. **Untested here at any value** — larp's own warning is the flicker this repository set out to avoid: *"The game drops texture detail to fit; too low and textures load and drop in turn."* |
| `-TextureAwayMs <n>` | How long a texture slot found unmapped is kept before being given up, in ms. foxhound's default is 3000, set to cover the 0.3-2 s stall it measured when a title moves a texture in streaming memory; raise it for a title that stalls longer. Values under 3000 are passed but flagged on screen, and 0 (give up at once) is the blinking itself. foxhound only. Not measured against a flicker count |
| `-TextureRoomPercent <n>` | Where host copies of textures start being let go, as a percentage of the card budget (foxhound clamps to 50-97). Unset, the line is the budget less the larger of 768 MB and a twentieth of it, floored at 90 percent. Below that line less 2 percent nothing is evicted for ten minutes, so **headroom is the anti-flicker lever and a smaller budget is the opposite**. The run computes the default line for your card and says whether your value starts eviction later or earlier -- on the 16,368 MB card here, upstream's own suggested 94 is earlier than the 95 it already uses. foxhound only |
| `-EnvPrefix <NAME>` | Forces the switch prefix instead of taking it from the layer's exe name. Every fork read so far names its switches after its own exe — `victory.exe` with `VICTORY_*`, `larp.exe` with `LARP_*` — so this is only needed by a fork that renamed the exe and kept the old switch names. The run prints a yellow line when it is in force, so a wrong guess is visible rather than silent. Verified on a fixture: `-EnvPrefix victory` on a folder holding `bin\kestrel.exe` sent `VICTORY_*` |

Read from larp's own `bin\launch.ps1`, which also fixes its command line:
`larp.exe run "<title>" --execute [--console series-s] [--stream-budget N] --
[-skipToIIS]`, and its real environment switches: `LARP_FRAME_RATE`,
`LARP_HOST_MAX_WAVE` (32 or 64 lanes), `LARP_CORES`, `LARP_PRELOAD_THREADS`,
`LARP_LEAVE_OUT`, `LARP_AMD_LEAVE_OUT`, `LARP_PIPELINE_HOLD`,
`LARP_PIPELINE_WAIT_MS`. Its defaults for the thread counts are already
`fast` and `max`, so this profile does not override them.

### What the leaderboard says, and what it does not

PortWatch scores builds from players' own reports, all at 1440p upscaled to
4K with no frame generation. On 2026-12-08 the two ahead of the rest were
larp forks: CNF at 89.4 % and 27.2 fps, `iceboerg00/larp-amd` at 88.5 % and
28.8 fps with **12 GB of video memory and 12 GB of RAM**. That memory figure
is the interesting one here, against the 24 GB of host-side memory
[MEASUREMENTS.md](MEASUREMENTS.md) cannot account for.

foxhound is not on that leaderboard at all, in either the ranked list or the
removed one. **Nothing here has been run on a larp build**, so none of those
numbers is a measurement of this profile.

## foxhound and VIctory

[foxhound](https://github.com/readmet3xt-lab/foxhound) is the same engine as
VIctory: its layer is `victory.exe`, its settings file is
`victory.example.toml`, its switches are `VICTORY_*`. ScarlettPort is a fork of
the same upstream, which is why most switch names are identical once the prefix
is off.

> **Checked 2026-12-08: foxhound's releases and tags are gone.** The repository
> is alive and its code is unchanged since 2026-12-03 (last push 2026-12-04),
> but it now carries **0 releases and 0 tags**, and the v0.8.3.5 download that
> existed on 2026-12-04 answers **404**. Marvisak/VIctory, the upstream, answers
> *"Repository access blocked"*. Nothing here can get you a copy of either;
> if you already have one, keep it. This profile is written against
> foxhound 0.8.3 / 0.8.3.5 and the switch list in
> [`profile/foxhound-switches.txt`](profile/foxhound-switches.txt) was taken
> from that build.

This profile drives it. It finds `victory.exe`, works out every setting as it
always did, then sends them as `VICTORY_*` instead of `SCARLETT_*`.

**35 of the 110 settings do not exist there** — they are ScarlettPort's own
additions — and they are **not** set. Setting `VICTORY_GPU_DETILE` on a runtime
that has never heard of it would do nothing while the screen said it was on.
The profile prints the list instead, by name, so you can see what you are not
getting. The largest absences are `GPU_DETILE`, `FILE_BACKED_PAGES`,
`TEXTURE_SOFT_MB`, `LOWSPEC_ADAPTIVE` and `SLOT_EVICT`.

`profile/foxhound-switches.txt` is the list the translation reads, with the
command that regenerates it from a clone.

### What foxhound has that ScarlettPort does not

It is not ScarlettPort with pieces missing: it solved some of the same problems
differently, and one of those is the problem this repository is stuck on.

| | |
|---|---|
| `-TiledWindows` | one-sided windows become reserved buffers whose 64 KiB pages get memory only as they are filled; a page never written holds none. This is the shape of the fix for the 24 GB of host-side memory [MEASUREMENTS.md](MEASUREMENTS.md) cannot account for, and foxhound's own note credits the idea to the XCL project — the same source that reading came from |
| `-TileHeapMb <n>` | MB of tiles in one heap of that pool, 4 to 64 |
| `-GuardHot <ms>` | maps to `VICTORY_GUARD_PAGES_HOT_MS`, which opens a faulting block whole instead of a page at a time. Their figure: up to nine faults where one did, with 2,900 one-page faults a frame at world entry |
| `-WarmAll` | warm **every** recorded pipeline instead of only the ones the title draws first. The cheap pass is the default because it was measured: 2,079 pipelines in **183 s**, none failed, and the next run loaded 1,167 from the library instead of compiling them in play. The full 83,558 is hours of CPU on the same figures and has to be redone after a driver update. Use this if you would rather pay once and never compile mid-scene |
| `-AmbientShape` | **the stand-in for the missing title profile's light.** Without a profile foxhound's light estimate cannot find the title's light passes, so the title's own light runs with nothing to stop its rays: rooms stay black while every lamp and window blows out. `VICTORY_AMBIENT_SHAPE=1` finds those passes by the places their tables bind instead. Confirmed working here — the engine answered *"the title profile names none of its programs; they are looked for by the places their tables bind… profile=false"* and found **22 programs**, role `Air`. Frame rate was unchanged: 29.9 fps median against 30.0 without it. Off by default because foxhound's own note says that, checked against a profile, the shape search picked the wrong passes — so judge it by eye |
| `-SkipIntro` | Passes the title's own `-skipToIIS`, the argument larp's `bin/launch.ps1` sends unless asked for the intro. Every layer in this family takes title arguments the same way (`#[arg(last = true)] title_args` in `apps/victory/src/main.rs`, handed on through `set_title_args`), and the run prints the arguments it sent. **Verified end to end and it does not reach the world on this title build**: the process command line showed `-- -skipToIIS`, the log showed the title asking for its arguments, and the screen stayed at 30.0 fps / 13 draws per frame. Kept because it is the documented mechanism and costs nothing, not because it works here |
| `-TitleArgs <a>,<b>` | Arbitrary arguments for the title itself, sent after a bare `--`. Same mechanism as `-SkipIntro` |
| `-GuardRestAb <a>:<b>` | **the engine's own A/B for the guard rest, and the format two earlier attempts got wrong.** Comparing two runs is worthless because no two runs load the same scene -- which is why `-GuardHot 50` showed nothing conclusive. `VICTORY_GUARD_REST_AB` alternates inside one run, 20 s each way, writing `guard-rest switch <ms> on|off` to the log at every change. Two values were sent here before and **both wrote nothing**: `1`, then `ab` (because the siblings `VICTORY_GUARD_FIRST` and `VICTORY_ASK_PRIORITY` both read `=ab` in the engine's strings). Reading `victory-gpu/src/watch.rs` settled it: the value is `<a>:<b>` in **microseconds**, split on `:`, and anything that fails that parse is silently ignored -- so those two runs were never going to log anything. The script now validates the format before sending it and refuses in red otherwise. **Why 500:3000 is the pair to run:** foxhound's default is 3,000 us; it shipped 500 in 0.8.3, measured on one PC -- *"frame median 1.0 ms less (31 of 41 neighbouring 20 s windows; RTX 4070, Ryzen 5 5600X, Series S)"* and ~10 MB a frame fewer block copies -- then reverted to 3,000 *"until it is measured on more"*. This is that second machine. Still needs the world loaded: at a menu the guards cost 0.00 ms, so there is nothing to alternate |
| `-CardBudgetMb <n>` | **measured on foxhound, and it cuts both ways.** It caps what the layer asks of the card, which does reduce host commit — 12.04 GB against 13.98 GB at the same process age — because WDDM charges card memory to the process. But at 8192 MB on a 16,337 MB card the texture queue reached its line in 54 s and said `no room, new textures wait`, which the default budget never did. Of the line, 3,425 MB is render targets and card copies, not textures, so the cap comes almost entirely out of streaming headroom. Worth it on a card small enough that the host is starved anyway; wrong on a card with memory to spare, and the script now says so under 60 % of the card. See [MEASUREMENTS.md](MEASUREMENTS.md#measured-it-works-by-a-third-of-what-was-predicted-and-it-costs) |

`-CardBudgetMb` has now been measured on foxhound. The other three are **off by
default and untested on either runtime**, and everything else in
MEASUREMENTS.md was measured on ScarlettPort; none of that carries over to
foxhound without a run.

### What a foxhound run looks like now

Pointing `-ScarlettDir` at an unpacked release folder is enough:

```
Runtime          VIctory / foxhound  (...oxhound-windows-x64)
Card budget          8192 MB (VICTORY_VRAM_BUDGET_MB)
                 53 settings sent as VICTORY_*
                 18 are ScarlettPort's own and are NOT set here:
                 BCPack tables beside the layer (found by foxhound itself)
                 pipeline list beside the layer (VICTORY_PIPELINE_LIST)
```

53 of this profile's settings reach foxhound under its own names; the 18 that
are ScarlettPort's own are named rather than set into the void.

One caveat from their README: without a *title profile* foxhound runs with
less, and that profile lives outside their repository.

### Black cutscenes on a foxhound release: the BCPack tables

Measured here, and worth knowing before blaming the runtime. A foxhound release
run showed black cutscenes. Its log says why, in its own words:

```
dstorage: BCPack textures are filled with flat grey blocks: no BCPack table
file: none named by VICTORY_BCPACK_TABLES, none in a title profile
(table "bcpack"), and no bcpack-tables.bin beside the title, this program,
the launcher...
```

**2,135 requests and 159 MiB of textures were filled with flat grey.** BCPack
is the console's texture compression; with no tables the runtime cannot decode
it and substitutes a flat colour, which on a cutscene is most of the screen.

ScarlettPort does not have this problem because it compiles the same table file
into its binary — `crates/scarlett-formats/src/bcpack-tables.bin`, 77,982 bytes.
foxhound moved to reading it at run time and its release zip does not carry one.

The fix is to put a `bcpack-tables.bin` in one of the four places it looks.
Beside `victory.exe` is the simplest. After that the log reads:

```
BCPack: the table file ...cpack-tables.bin is used (77982 bytes)
PROFILE not-loaded | bcpack=ok
```

and `flat grey blocks` stops appearing: **0 occurrences against 2,135 requests
before.** Verified on a run here.

`launch-wave64.ps1` now does this part for you on a foxhound runtime. If a
`bcpack-tables.bin` sits beside the layer it says so and leaves foxhound to
find it; otherwise it looks beside this script and in a ScarlettPort checkout
next to this one, and names what it found in `VICTORY_BCPACK_TABLES`. With
nothing to point at, it says in red that packed textures will be flat grey and
that this looks like black cutscenes, rather than letting you find out in a
cutscene. **The file is not in this repository and will not be**: foxhound's
`docs/asset-policy.md` forbids shipping it and the same rule applies here. The
script only points at a copy already on your disk — it copies nothing and
downloads nothing.

`PROFILE not-loaded` remains, and cannot be fixed from here. The title profile
carries the executable patch sites (output size, upscaler route, frame rate),
the roles its shaders play and its data tables. foxhound's asset policy keeps
every title profile out of its repository and out of its releases on purpose,
so there is none to fetch: it is handed out separately through the project's
own community channels. Without it foxhound runs at the game's own 4K output
instead of 1440p, with no DLSS, FSR or frame generation, at 30 fps, and its
light estimate cannot find the game's light passes.

One part of it can be built locally. `victory.exe title-profile pipelines
<out>` writes the pipelines earlier runs created as a profile's `pipelines`
table, and `VICTORY_PIPELINE_LIST` reads such a file without a profile. Done
here: 50,328,705 bytes, and foxhound read it back as `83558 listed, 83558 in
the record already, 0 added`. **It gained nothing**, which is the expected
answer — it was written from that same record. It earns its keep after the
cache is cleared or on another PC. The script sets it only when a
`pipelines.toml` is actually beside the layer.

That test printed something more useful than the table: `0 made before`. None
of the 83,558 pipelines was compiled for the current translator-and-driver
key, so each one was being compiled the first time it was drawn, in play.
`victory.exe warm --used` compiled the 2,079 the game draws first:

```
2041 made in 183 s (0 have no host pipeline, 0 ended their process);
ms each: median 81.9, p90 2829.1, p99 13648.9, most 96415, sum 2276 s
```

183 s of wall time for 2,276 s of work, none failed. The median is 81.9 ms, not
the 1,510 ms a single-pipeline sample had suggested; the tail is what hurts, a
p99 of 13.6 s and a worst case of 96 s compiled while you play.

## Measured on

| | |
|---|---|
| CPU | AMD Ryzen 7 5700G, 8 cores / 16 threads |
| GPU | AMD RX 6900 XT, 16 GB (RDNA 2) |
| RAM | 32 GB, with a 48 GB fixed page file |
| Title | on a SATA hard disk |
| Runtime cache | on an NVMe SSD |
| OS | Windows 11 build 26300 |

For scale, from other projects on their own hardware: ScarlettPort reports
16–17 fps standing and 11–13 walking on an RTX 3060 with a Ryzen 5 5600X, and
22 fps median on an RX 9060 XT with a Ryzen 7 7700X — the best figure published
anywhere in this space. A 5700G is an APU with half the L3 cache of a 5600X, on
a workload that is sensitive to it.

> [!WARNING]
> **60 fps is not reachable here, by anyone.**
> A frame costs about 0.53
core-seconds upstream, so eight cores give roughly 15 fps at perfect scaling.
ScarlettPort's own stated goal is 30 and its status table still marks that as
not reached. If that is what you came for, no profile will give it to you.

## Upstream status

> [!IMPORTANT]
> The runtime this profile configures was removed from GitHub on 2026-12-01.
> If you do not already have it, nothing here has anything to configure.

On 2026-12-01 GitHub processed a DMCA notice from Take-Two against
`ZigZagBoi1/ScarlettPort` and its fork network of 282 repositories. The
runtime this profile configures, and the four projects it descends from or
borrows settings from, all return HTTP 451 and are no longer reachable there.

This repository is not a fork and was not part of that network. It is left up
because of what it contains, which is set out and made checkable in
[`DISCLAIMER.md`](DISCLAIMER.md): configuration values, two scripts, a front
end and one 36-line patch. No title material, and nothing derived from one.

Practically: **the runtime is no longer available from its original home, and
this repository does not host it, fetch it or supply it.** If you do not
already have it, these scripts have nothing to configure and will say so and
stop. Names are kept below for attribution, which the GPL requires; the dead
links have been removed rather than left to rot.

[`LEGAL.md`](LEGAL.md) sets out the texts that actually govern this — GitHub's
DMCA policy and 17 U.S.C. § 512, which is the process that reaches a repository
hosted in the United States; and France's article L122-6-1 of the Code de la
propriété intellectuelle with Directive 2009/24/EC, with an honest note that the
interoperability exception bears on the runtimes rather than on this repository,
since wave64 decompiles nothing. Every text is linked so you can read it instead
of trusting a summary.

> [!NOTE]
> That file does **not** claim a takedown would be impossible or illegitimate.
> Anyone can file a notice about anything and GitHub acts before any of it is
> tested. What a project can do is make a notice against it unfounded on the
> facts, and make those facts checkable by a stranger: each release now carries
> `check-report.txt`, written by GitHub's own runner, naming the commit and the
> number of tracked files searched for title-derived material. Evidence made by
> a third party's machine before any dispute is worth more than a paragraph
> written after one.

## How the pieces fit

Nothing here emulates anything. The title's own x64 code runs on your CPU;
only its RDNA 2 GPU code is recompiled. wave64 sits beside that, setting
values and touching Windows — it is not in the picture path at all.

```mermaid
flowchart LR
  U([you]) --> W["wave64.exe<br/><i>window</i>"]
  W --> S["launch-wave64.ps1<br/><i>the profile</i>"]
  S -->|"~60 SCARLETT_* values"| R["the runtime<br/><i>ScarlettPort</i>"]
  S -->|"page file · working set<br/>memory sampling · measurement"| O["Windows"]
  R -->|"runs as it is"| X["title x64 code<br/><i>native, untouched</i>"]
  R -->|"recompiled per draw"| G["RDNA 2 GPU code"]
  O -.->|"commit limit · physical RAM"| R
```

### What each runtime gets

The tuning is ScarlettPort's. The Windows-level work is not, so the other
runtimes get it — and the launcher says which of the two you are getting.

```mermaid
flowchart TB
  S["launch-wave64.ps1"]
  S --> A["<b>Windows-level work</b><br/>every runtime"]
  S --> B["<b>SCARLETT_* tuning</b><br/>ScarlettPort only"]
  A --> A1["48 GB fixed page file"]
  A --> A2["minimum working set"]
  A --> A3["memory samples · frame line"]
  B --> B1["card budget · texture caps"]
  B --> B2["worker pools · pipeline wait"]
  B --> B3["file-backed page pool"]
  A1 --> P["ScarlettPort · XCL · Five Star"]
  A2 --> P
  A3 --> P
  B1 --> Q["ScarlettPort"]
  B2 --> Q
  B3 --> Q
```

### The two ceilings

This is the whole project in one diagram. A driver compile has to clear both
floors, and each failure looks completely different on screen. 1,402 pipelines
died on the left one; a later run lost 2 to the right one.

```mermaid
flowchart TB
  P["driver asked to build a pipeline"] --> C{"free commit<br/>over 4,096 MB?"}
  C -->|no| R1["refused 0x8007000E<br/><i>black screen, missing text</i>"]
  C -->|yes| M{"free physical RAM<br/>over 1,024 MB?"}
  M -->|no| R2["throttled<br/><i>frame collapses to 4 fps</i>"]
  M -->|yes| K["pipeline built"]
```

The left floor is fixed by the page file, which is why that step is not
optional. The right one is why the texture cap is sized from installed RAM and
why the launcher holds a minimum working set.

## What this is

ScarlettPort is a bring-your-own-copy compatibility layer: the title's own x64
code runs natively on your CPU and its RDNA2 GPU code is recompiled for your
card. It is not an emulator and this repository does not change that.

Every surviving project in this space is tuned for NVIDIA. ScarlettPort's engine
is rebased onto VIctory-NVIDIA; AnyXboxX states in its own README that it is
"focused on NVIDIA" and that "AMD cards work too, but less well". The four
AMD-oriented forks that existed (Belobug, avatarmanz, CGBJ-VIctory, DexNom) were
all removed from GitHub in late November 2026.

This repository is the AMD side of that gap. It is a **profile and a launcher**,
plus one patch to the upstream engine. It is not a fork of the engine.

## What this is not

- Not an emulator, and not a step towards one.
- Not a copy of ScarlettPort. You install ScarlettPort yourself.
- Not a place where any title's code, assets, data, dumps, shader caches or
  pipeline caches are kept. Supply your own legally purchased copy. Note that
  `known-pipelines.bin`, `known-shaders.bin` and the `shaders` folder in the
  runtime cache are **derived from the title** — they are excluded by
  `.gitignore` and must never be published.
- Not a performance miracle. Read the ceiling below before you install it.

## What it is built on

| Component | Source | License |
|---|---|---|
| Runtime and engine | ScarlettPort (`ZigZagBoi1/ScarlettPort`), commit `75e38d2` (2026-11-30) | GPL-3.0-or-later |
| Engine lineage | VIctory (`Marvisak/VIctory`) → VIctory-NVIDIA (`trustno1-coder/VIctory-NVIDIA`) | GPL-3.0-or-later |
| Worker-pool sizes | AnyXboxX (`LooperSalty/AnyXboxX`) `crates/anyxboxx/src/run/settings.rs`, `BIG_POOLS` | GPL-3.0-or-later |
| Pool lineage | Vice-Tay (`TaynanGT/Vice-Tay`) (AnyXboxX's own base) | see upstream |
| This repository | the launcher, the profile, the patch, these docs | GPL-3.0-or-later |

Nothing here is original engine work. The three ideas that matter were taken
from the projects above and are credited inline in the scripts.

## What it changes

<details>
<summary><b>1. File-backed physical pages on Windows &mdash; the patch, and why</b></summary>
<br>
`patches/0001-file-backed-physical-pages-on-windows.patch`, one line of logic in
`engine/crates/scarlett-hle/src/modules/xmem.rs`.

Upstream gates `SCARLETT_FILE_BACKED_PAGES=1` behind a Wine check
(`on_wine().then(|| PAGE_FILES.get())`), so on Windows it does nothing. But a
`SEC_RESERVE` pagefile section is charged to the Windows commit limit as soon as
it is mapped, resident or not. On this machine the title's page pool stood at
**3,977 MB of commit with 0 MB in memory** while the PC had 2,653 MB left to
commit. A section over a sparse file is charged to the file instead.

The code path was already there and already correct for Windows — `Section::new`
handles it explicitly ("a real file mapping takes neither `SEC_COMMIT` nor
`SEC_RESERVE`") and there is a native unit test
(`file_backed_pages_alias_data_and_the_last_view_owns_the_file`, passes on
Windows). Only the gate was lifted. It stays opt-in behind the same switch.

Cost: file-backed sections are deliberately not eligible for native GPU import.
On this title that costs nothing — the run log already said `not one
native-import-eligible stretch of a section: Scattered`, so the import was not
happening anyway. On another title it might cost something.

**This patch belongs upstream, not here.** It fixes a real problem for anyone
with 32 GB of RAM or less. It is kept in this repository only until it is
submitted and accepted.

</details>

<details>
<summary><b>2. Worker pools, taken from AnyXboxX</b></summary>
<br>
ScarlettPort's defaults are `THIN_THREADS=8`, `UNDER_THREADS=6` and
`LAND_THREADS=available_parallelism()/4` capped at 4 — on a 16-thread CPU that
is **8/6/4**. AnyXboxX measured exactly that configuration against **12/8/6**
and switches to the larger set from 16 logical CPUs. Their comment records the
landing pool sitting full before and not after.

The launcher applies 12/8/6 from 16 logical CPUs, as they do. Their measurement
is quoted below; it is theirs, not ours.

</details>

<details>
<summary><b>3. A profile sized from the machine, and four settings that were wrong</b></summary>
<br>
`profile/launch-wave64.ps1` reads the real commit limit and sizes the caches
from it, instead of using fixed numbers. It also corrects four settings that
were wrong in the profile this started from:

| Setting | Was | Why it was wrong |
|---|---|---|
| `SCARLETT_TEXTURE_SOFT_MB` | 12288, labelled "VRAM" | It caps **host RAM** copies of textures (`resource.rs`), not VRAM. At 12288 it never triggered. |
| `SCARLETT_VRAM_BUDGET_MB` | unset | This is the actual card budget. Nothing capped the card. |
| `SCARLETT_PIPELINE_WAIT_MS` | 8 | The default is **500**, not 0. 8 ms discards draws before a worker finishes. |
| `VICTORY_*` (7 variables) | set | The engine reads `SCARLETT_*` only. `grep -r 'VICTORY_' engine/**/*.rs` returns nothing. |

It also never sets `SCARLETT_SHADER_LOOP_LIMIT`. In this engine that is a
`diagnostics`-feature switch whose default is 2^20; forcing a low value
truncates every translated loop.

</details>

## What is actually measured

**Everything in this section was measured on one machine: Ryzen 7 5700G
(8 cores / 16 threads), RX 6900 XT 16 GB, 32 GB RAM, Windows 11 26300, title on
a SATA HDD, runtime cache on an NVMe SSD. One run per figure. No A/B repeats.**

The figures are in [What was fixed](#what-was-fixed) and are not repeated
here, so the two cannot drift apart.

The mechanism behind the refusals, from the engine's own log:

```
compile memory floors: physical_mb=1024 commit_mb=4096
the PC has 4,024 MB free and 2,082 MB left to commit
1402 host pipelines failed (608 compute; 443 graphics; 351 mesh) 0x8007000e
```

`scarlett_gpu::compilemem` starts a driver compile only while free commit stays
above `SCARLETT_COMMIT_FLOOR_MB` (4,096). Free commit fell under it, so every
compile was refused and every draw that needed one was dropped. This is why the
picture stayed black and why text was missing — not a rendering fault.

### What is NOT measured

Be clear about this before installing:

- **No frame rate of our own.** Not one fps figure in this repository was
  measured on this profile. The numbers quoted below are upstream's, on their
  hardware.
- **12/8/6 is not verified here.** It is applied on the strength of AnyXboxX's
  measurement on a different CPU.
- `SCARLETT_FETCH_CHECK=1` is applied on the strength of upstream's own
  `docs/PERFORMANCE_FINDINGS.md` ("48 ms of a 120 ms frame"), unmeasured here.
- The opening cinematic is not confirmed to render. Upstream marks it
  "very slow unless skipped".
- No long session. No crash-free run of any length is claimed.

## Quoted from upstream, not measured here

| Source | Figure | Hardware |
|---|---|---|
| ScarlettPort README | 16–17 fps standing, 11–13 walking | RTX 3060 + Ryzen 5 5600X |
| ScarlettPort README | 22 fps median | RX 9060 XT + Ryzen 7 7700X |
| ScarlettPort README | a frame costs ~0.53 core-seconds, 0.16 of it the title's own code | as above |
| AnyXboxX settings.rs | 8/6/4 → 19.6 fps median (p10 5.7); 12/8/6 → 23.8 (p10 11.9) | RTX 4070 SUPER + i7-13700KF |

---

## The ceiling

At 0.53 core-seconds per frame, 60 fps needs about 32 cores at perfect scaling.
An 8-core CPU gives 0.53 / 8 = 66 ms, or about **15 fps**, and the 5700G is an
APU with half the L3 cache of a 5700X on a workload that queries write-watch
over 100,000 memory regions per sample. ScarlettPort's own stated goal is 30 fps
and its status table still marks that as not reached.

Frame generation does not lift that: it shows frames it did not render. It also
runs on Radeon, which this README said it did not until 0.3.17 — the engine asks
for "DLSS upscaling (Quality, Balanced or Performance, not DLAA) **or** FSR
upscaling", and FSR upscaling is AMD's own path. `-FsrUpscale -FrameGen 2` is
how to ask for the pair; nothing here has been measured with either on, and a
frame-rate figure taken with frame generation is not comparable with any figure
in this repository. An untested FSR 4 mode exists in the F1 menu.

### 30 fps is out of reach here too, and the frame line shows why

30 fps is 33.3 ms a frame. A frame line measured here put the submitting thread
at **78.8 ms**, made up of:

| | ms |
|---|---|
| the lists' steps | 37.2 |
| of which refreshes (22.1 refreshes over 10,522 items, 9,451 "known to copy nothing") | 22.1 |
| copies in card memory | 9.7 |
| asking the write watch | 5.2 |

Nine out of ten of those refreshes copy nothing, which looks like the obvious
win. It is not enough. **Remove every single one of the 22.1 ms and the thread
is still 56.7 ms, which is 17.6 fps.** To reach 30 the whole thread would have
to come down by 45 ms, and the remaining 56.7 is real work: recording lists,
copying into card memory, and the write watch that keeps title memory coherent.

There is one switch aimed straight at those refreshes —
`SCARLETT_REFRESH_LOCKLESS`, exposed as **Lockless texture refresh** in the
launcher and `-Lockless` on the script. It is off in the engine and unmeasured
here, so it is off unless you ask for it, and the arithmetic above is why it is
presented as a smoothness experiment rather than a route to 30.

**If you are here for 60 fps, this profile will not give it to you and neither
will any other. The same is true of a constant 30 in the open world.** What it
is for: no memory saturation, no pipeline-compile freezes, and the worst frames
made less bad.

---

## Other runtimes

This profile began as ScarlettPort-only, and its tuning still is: the ~60
`SCARLETT_*` values mean nothing to any other runtime, and the patch is a diff
of ScarlettPort's own source.

What is **not** runtime-specific is the part that took longest to find — the
page file and the commit limit, the minimum working set, the memory sampling
and the frame measurement. Those are Windows, not the engine. So the launcher
accepts other runtimes with that work and without the tuning, and says which
of the two you are getting rather than letting you assume.

| Runtime | Detected by | Tuning | Tested here |
|---|---|---|---|
| **ScarlettPort** | `engine\target\release\scarlett.exe` | full | yes |
| VIctory | `target\release\victory.exe` | none | **no** |
| [XCL](https://github.com/xcl-dev/xcl) | `target\release\xcl.exe` | none | **no** |
| Five Star Recomp | `artifacts\bin\FiveStar.Cli\release\fivestar.exe` | none | boots and renders, **menus only** |

> [!IMPORTANT]
> **Checked 2 December 2026: three of those four are no longer on GitHub.**
> Not from a tracker — from asking GitHub for each one.
>
> | repository | HTTP |
> |---|---|
> | `ZigZagBoi1/ScarlettPort` | **451**, unavailable for legal reasons |
> | `LooperSalty/AnyXboxX` | **451** |
> | `ThatRecompDev/five-star-recomp` | **404** |
> | `xcl-dev/xcl` | 200 |
> | `brcly/TuxBox` | 200 |
> | `ProjectLeonida/Mandy` | 200 |
>
> GitHub's DMCA records carry Take-Two notices dated 1 December naming the 451s.
> wave64 is a profile, a launcher and one patch — it contains none of those
> projects' code and never did, which is why it is still served. But **its base
> runtime is one of the 451s**, so the link that used to be here would send you
> to a blocked page, and the Five Star link to a 404. Both are removed rather
> than pointed at a mirror: a mirror of a repository under notice is the
> notice's problem, not a fix, and this project will not send you to one. If
> you already have a copy, wave64 detects it and works exactly as described.

**"Make it work with AnyXboxX" — here is the honest answer.** AnyXboxX is one of
the 451s. Its live continuation is [El1xr](https://github.com/kylepelham/El1xr)
(GPL-3.0, a fork of AnyXboxX), and wave64 does **not** drive it, for two reasons
found by reading it rather than assuming: its `El1xr.exe` is a GUI launcher with
its own settings and `--tab` views, so it is wave64's peer and not a runtime to
hand a folder to; and it carries a full VIctory copy in `third_party/`, which is
exactly what wave64 refuses to do.

What wave64 *can* drive is the engine underneath both of them. VIctory's own
command line is `run <exe> --execute --console <model>` — read from its `clap`
definition, not guessed — which is the same shape as ScarlettPort's, so the
existing code path runs it unchanged. It gets the Windows-level work and no
tuning: its switches are `VICTORY_*`, every switch in this profile is
`SCARLETT_*`, and a repository check fails the build if a `VICTORY_` variable
ever appears here.

Five Star was built here from source with .NET SDK 10.0.404 and **it boots the
title on this Radeon card.** It rendered the pre-game screens correctly at
3840x2160 — text, sliders, button prompts, all of it — over 6,600 presents with
**0 faults** and 244 warnings.

What that is not is a frame-rate comparison. The run settled at a 33.3 ms mean
interval, which is exactly 30 fps, because it never left the brightness
calibration screen: that screen waits for a button press, and 30 fps is the
title's own cap there. It is the same cap wave64 reports in menus. **Nothing
here says anything about Five Star in the open world**, and until someone drives
it past that screen nothing should be read into the 30.

Of its 244 warnings, 25 are work actually skipped: 20 pipelines "not made within
60.0 s of its first use", which is the same first-use compile cost wave64's
preload exists to remove, and 5 ray-tracing stand-ins that need `--raytracing`.
One program was refused outright by its translator —
`UnsupportedProgramException: group of 128 threads holds several waves` — and 97
warnings are wave64 notices (`native; program wave 64`), so it translates wave64
natively on RDNA 2 as well. The loader exited 1 with no fault recorded and I
have not established why.

Its prerequisites are its own, not anything wave64 does, and after
installing the [Microsoft PC GDK](https://github.com/microsoft/GDK) its `doctor`
passes every check here but one:

| check | state here |
|---|---|
| dump, loader, `dxc`, disk, Windows | ok |
| GDK (`xgameruntime.lib`, x64) | ok — `Microsoft GDK\261000\windows\lib\x64` |
| BCPack tables | **warn**, and it stays that way |

The GDK is the 64-bit `xgameruntime.lib` that names the GDK thunks; without it
every GDK call fails. It is a proprietary Microsoft SDK under its own
[EULA](https://aka.ms/GDK_EULA), a multi-gigabyte install, and
`winget install Microsoft.Gaming.GDK` puts the library where Five Star looks.

The BCPack tables are the one wave64 does not solve for you. Without them BC3,
BC6H and BC7 pages stay undecoded and BC4 and BC5 decode only approximately, so
the loader writes placeholder blocks. Five Star refuses to ship them, **wave64
does not ship them either**, and you supply that file yourself or accept the
placeholders.

> [!NOTE]
> **An earlier version of this file said those tables "cannot be derived from a
> dump". That was wrong, and it was this project's claim to get right.** It
> repeated Five Star's wording without checking it.
>
> [`Ahmet-Dedeler/bcpack-rs`](https://github.com/Ahmet-Dedeler/bcpack-rs)
> (MIT **or** Apache-2.0, so GPL-compatible) states that it decodes BC1, BC3,
> BC4, BC5 and BC7 and has solved BC6H entropy, and that it holds the complete
> constant tables as JSON. Two parts matter separately:
>
> - **The rANS entropy tables are Microsoft's own public release.** Its
>   `THIRD_PARTY_NOTICES.md` takes them from
>   [`microsoft/silicon-rans`](https://github.com/microsoft/silicon-rans) commit
>   `2f6827d`, which Microsoft publishes under **MIT**. Published under MIT is
>   the opposite of undistributable.
> - **The per-codec dictionaries and rank tables were derived**, against retail
>   texture pools. It reports byte-identical output against a reference decoder
>   on all 35 BC3, 77 BC4, 333 BC5 and 5,167 BC7 chunks across 57 stores. BC1's
>   index codebook is *fitted*, not exact: two independent fits agree on 248 of
>   256 entries, and a held-out check gives a median 34.7 dB against a 37.9 dB
>   plain-BC1 ceiling.
>
> Those are their figures on their hardware, read from their README, not
> reproduced here.

<details>
<summary><b>Reconstructing <code>bcpack-tables.bin</code> was attempted. It cannot work, and here is the arithmetic.</b></summary>

Five Star accepts exactly one file: `BcPackTables.cs` holds `FileSize = 77_982`
and a `Sha256` constant, and its own summary says *"Only the known file is
accepted: size and SHA-256 must match."* So a reconstruction has to be
byte-identical, not merely correct.

That class also states the layout field by field, which makes the sections
measurable. Working them out from its constants closes exactly on the file size,
with a clean 116 bytes per BC7 entry — so the model is right:

| section | bytes | can it be sourced? |
|---|---|---|
| rANS models (128 × 9 u16) | 2,304 | yes — Microsoft's MIT `silicon-rans`, and Five Star says these equal its own models |
| rank tables (BC1 256, BC3 64 + 256, BC4 64, BC5 64) | 704 | in `bc3/bc4/bc5.json`; BC1's is **fitted** |
| BC7 control words (512 × u16) | 1,024 | in `bc7.json` (285 control codes) |
| BC1 dictionary (255 × 22) | 5,610 | fitted, 248/256 entries agree between two fits |
| BC3 dictionary (255 × 40) | 10,200 | yes |
| BC4 dictionary (255 × 18) | 4,590 | yes |
| BC5 dictionary (255 × 36) | 9,180 | yes |
| **BC6H dictionary (255 × 58)** | **14,790** | **no — it does not exist anywhere public** |
| BC7 dictionary (255 × 116) | 29,580 | single-subset entries in `bc7.json` |
| | **77,982** | |

**19.0% of the file is the BC6H dictionary, and nobody has it.** bcpack-rs's
`data/` holds `bc1_quad_table.json`, `bc1_window.json`, `bc3.json`, `bc4.json`,
`bc5.json` and `bc7.json` — there is no `bc6h.json`. Its README says *"BC6H
entropy solved"*: the entropy stage, not the block dictionary. The GPU project
built on it says some 128-bit block-mode dictionary entries are still work in
progress.

So this is not a precision problem that a better fit would close. A fifth of the
bytes are absent, and the gate is an exact hash. Even the parts that exist would
not help: Five Star itself recorded that its own fitted BC1 window was *"off in
54 slots"* against the real file. Separately, a branch of bcpack-rs carries a
patent note (`US11234023B2`) that this project has not evaluated and is not
competent to.

**Verdict: blocked, and quantified.** Not "hard" — 14,790 specific bytes that do
not exist publicly. If a BC6H dictionary is ever published, the remaining 81%
has a documented layout and a plausible source, and the attempt becomes worth
repeating. Until then it is not.
</details>

> [!WARNING]
> **Its setup wants about 107 GiB, not the 2.8 GiB its own check estimates.**
> `fivestar setup` ran clean here in 22 minutes — dump verified, 25,908 shader
> programs extracted, the console pipeline cache read, and the loader's GDK
> table built from 416 named thunks. It then left 107.4 GiB in its work folder,
> of which **106.3 GiB is exported textures**. Its `doctor` had said "about
> 2.8 GiB needed", which covers the steps before the texture export. The work
> folder defaults to `%LOCALAPPDATA%\FiveStar\<titleid>-<version>`, so on a
> machine whose Windows drive is the small fast one that is 106 GiB onto the
> wrong disk. Pass `--work <dir>`, or move the `textures` subfolder to a large
> drive and leave a junction behind: the textures are bulk, while the shaders
> and pipelines are about 1.2 GiB and want to stay on the fast disk. The
> junction was done here — 355,130 files moved with none failed, and `doctor`
> still reports every step done and the full 106.3 GiB — so it works, and it
> keeps the hot 1.2 GiB off the slow drive, which `--work` alone does not.
> Without the BCPack tables 1,985 texture pages are skipped outright.

The earlier `src\FiveStar.Cli\bin\Release\net8.0` paths in this file were
guesses and were wrong: that repository uses the artifacts output layout, so
nothing lands under `src\...\bin\Release` at all.

[TuxBox](https://github.com/brcly/TuxBox) is **not** in that table, and an
earlier version of this file wrongly said it was. It is not a launcher: its
`build.py` produces DLLs that sit beside the game, which then runs under
Windows or Proton directly, and its only executable is `xshader`, a shader
compiler. There is no `tuxbox run`.

> [!WARNING]
> Only ScarlettPort has ever been run here. The other three are listed from
> their own documented command line, which is `run <folder>` for all of them.
> `-Preload` is skipped on them, since that is a ScarlettPort command.

---

## Does this work on NVIDIA?

**Probably, and it has never been tried.** Both halves of that matter.

Nothing in this profile is gated on the card's vendor, and nothing in the
engine gates these switches on it either. The memory work is about Windows —
the commit limit, the page pool, host texture copies, the working set — and
not about the card at all. The worker-pool sizes were measured by AnyXboxX on
an i7-13700KF with an **RTX 4070 SUPER**. The wave32 fallback turns itself on
when a card reports 32 lanes, which is what the name here refers to: RDNA 2
runs a 64-lane program in one pass where a 32-lane card needs two.

So the launcher does not refuse a GeForce. It names the vendor it found and
says this has only been run on AMD.

### The one thing that really is the card's: the upscaler

Until 0.3.17 the profile left DLSS alone and said so. It no longer does: the
switches are wired, and `SCARLETT_OWN_UPSCALER` goes to 0 when another
upscaler is asked for, since asking the engine for both at once is not a
setting anyone wants.

| Switch | What it does |
| --- | --- |
| `-Dlss off\|dlaa\|quality\|balanced\|performance` | DLSS upscaling. The mode sets the scene's size, so it changes what is drawn, not only how it looks. |
| `-DlssPreset <letter>` | Passed through as given. |
| `-StreamlineDir <folder>` | Where NVIDIA Streamline's DLLs are. Nothing is downloaded here. |
| `-FrameGen 2..6` | Frames shown for each one rendered. DLSS Frame Generation on NVIDIA, FSR 3 frame generation on Radeon. |
| `-FsrUpscale` | AMD's own upscaler in place of the title's. Also counts as the upscaler frame generation needs. |
| `-FidelityFxDir <folder>` | Where AMD's FidelityFX DLLs are. |
| `-CheckUpscaler` | Runs the engine's own `upscaler-check` and stops. |

**None of it has been run here**, on any card. The switch names are read out of
the engine rather than guessed — `STREAMLINE_DIR`, `DLSS_MODE` and
`DLSS_PRESET` are the three its own `upscaler-check` names, and `FRAMEGEN`,
`FRAMEGEN_FRAMES`, `FSR_UPSCALE`, `FSR_FRAMEGEN` and `FIDELITYFX_DIR` are in
its settings table — but a name that exists is not a measurement. The bare
DLSS enable is deliberately left alone: which values it takes was not
established, and the mode is what `play --dlss <mode>` passes.

### What will most likely stop it, and why the launcher says so first

The engine refuses quietly. Each of its three requirements is therefore named
before the title opens, rather than left as one line in a log:

1. **A title profile carrying the upscaler route.** In the engine's own words:
   "DLSS, FSR and frame generation need a title profile with the upscaler
   route: none is loaded, the title's own output and upscaling run." **None is
   in this repository**, and a profile that only names shader roles is not one
   — the route lives in its output groups. This is the requirement most likely
   to be missing, and without it every switch above is set and does nothing.
2. **The vendor's DLLs**, at `-StreamlineDir` or `-FidelityFxDir`.
3. **The line of submissions.** DLSS Frame Generation needs `THIN=1` or
   `ASYNC_SUBMIT=1`; this profile sets `SCARLETT_THIN=1` already, so it holds
   unless you change it.

Two more edges the engine states and the launcher repeats: frame generation
will not start behind DLAA, which it does not count as an upscaler, and a
1440p output needs the unchanged retail executable — an FPS patch is enough to
void it.

Frame generation also takes card memory while the texture queue is already at
its line, so the card budget drops back to 70 percent of the card while it is
on instead of 85. That is a reasoned direction, not a measured figure.

### If you try it

The figures worth sending are the same three used throughout: median, 10th
percentile, and frames over 100 ms. With frame generation on, a frame rate is
not comparable with anything here — it counts frames that were shown, not
rendered — so send it with the generated frames named separately, or with
frame generation off.

## Hardware

Upstream's list, which this profile does not relax. The table under
[Measured on](#measured-on) is the machine every figure here comes from.

- Windows 10/11 x64 (developed on Windows 11 build 26300)
- A CPU with **AVX2** — most CPUs from 2013 on; pre-Haswell Intel and older
  Xeons cannot run it at all
- A Direct3D 12 GPU with **shader model 6.6 and mesh shaders**: RX 6000 or
  newer for this profile, which assumes RDNA 2. 12 GB of card memory or more.
- **32 GB of RAM, and RAM plus page file reaching at least 52 GB.** Upstream
  calls running out of memory the most common crash, and this profile exists
  largely because of it. On a 32 GB PC that means a page file of 20 GB or more;
  `configure-pagefile.ps1` sets 48 GB, which also covers the 44.8 GB peak
  measured here.
- Enough free space on the cache disk for the sparse page pool. The launcher
  leaves file-backed pages off under 24 GB free.
- Your own copy. Nothing about any title ships here.

---

## Software to install

### 1. ScarlettPort — pick one of two paths

<details>
<summary><b>Path A &mdash; the release build, and Path B &mdash; build from source</b></summary>
<br>
**Path A, the release build.** Easiest, and this profile works with it.

Download from [ScarlettPort releases](),
check the hash against the release notes, and unzip:

```powershell
Get-FileHash .\ScarlettPort.exe -Algorithm SHA256
```

From v0.5.6 each release also carried a signed build attestation, which is
stronger than a hash because it proves CI built it from public source:

```powershell
gh attestation verify .\ScarlettPort.exe --repo ZigZagBoi1/ScarlettPort
```

> [!WARNING]
> **Path A no longer has a source.** As of 2 December 2026 the upstream
> Releases page and its API both answer **451**, so there is nothing to
> download and that `gh attestation verify` has no repository to check against.
> Path A is therefore only for a file you already have, and its attestation can
> no longer be verified. If you do not already have `ScarlettPort.exe`, use
> Path B — build from a source checkout you already hold — or one of the
> runtimes in the table above that is still served. **Do not** take the binary
> from a mirror, a Discord or a video description: an unsigned executable from
> an unverifiable source is exactly the thing the hash and the attestation above
> existed to protect you from, and with the attestation gone nothing replaces it.

The release is not code-signed, so Windows and some antivirus products will warn
about it. Upstream documented this and published VirusTotal results.

**What you give up on Path A:** `patches/0001` cannot be applied to a prebuilt
binary, so the page pool stays on the Windows commit limit. Everything else in
this profile still applies. If you have a large page file and 32 GB of RAM, that
may well be enough.

**Path B, build from source.** Required for `patches/0001`.

| Tool | Why |
|---|---|
| [Rust via rustup](https://rustup.rs), MSVC target | builds the runtime. The engine pins its own toolchain in `rust-toolchain.toml`; rustup installs it on first use. |
| Visual Studio Build Tools, "Desktop development with C++" workload, plus a Windows 10/11 SDK | the MSVC linker and the Windows headers |
| Git | to apply the patch |
| D3D12 Agility SDK 1.614.1 | **Windows 10 only.** `scripts\setup-scarlett.ps1` fetches it from NuGet into `engine\target\release\D3D12`. Recent Windows 11 has a new enough Direct3D 12 and does not need it. |

If you use winget:

```powershell
winget install Rustlang.Rustup
winget install Microsoft.VisualStudio.2022.BuildTools --override "--quiet --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"
winget install Git.Git
```

Then:

```powershell
git clone 
cd ScarlettPort
git apply ..\wave64\patches\0001-file-backed-physical-pages-on-windows.patch
.\scripts\setup-scarlett.ps1
```

`setup-scarlett.ps1` runs the documented build and does the Agility SDK step. To
build by hand, this is the command from upstream's `docs/BUILDING.md`:

```powershell
cargo rustc --release -p scarlett --bin scarlett --features diagnostics --locked -- -C link-arg=/EXPORT:D3D12SDKVersion,DATA -C link-arg=/EXPORT:D3D12SDKPath,DATA
```

Two notes on that command, both checked in the source rather than assumed:

- The two `/EXPORT` flags are **already emitted by `apps/scarlett/build.rs`**
  (`cargo:rustc-link-arg-bins`), so a plain `cargo build --release -p scarlett`
  produces a binary with both symbols. Passing them again is harmless.
- `--features diagnostics` enables `SCARLETT_SHADER_LOOP_LIMIT`, `SCARLETT_AB`
  and the replay path. This profile never sets the loop limit and does not use
  A/B, so a build without the feature behaves identically for it. The
  measurement switches `-Measure` turns on (`SCARLETT_FPS_LINE`,
  `SCARLETT_CPU_LOG`) are **not** behind the feature.

Changing the engine's features or sources changes the translator hash, which
keys the shader cache. Build before you preload, not after, or you throw the
preload away.

</details>

### 2. This profile

Take the archive from
[releases](https://github.com/cat-project-hat/wave64/releases), check its hash
against the `.sha256` beside it, and unzip. Or clone:

```powershell
git clone https://github.com/cat-project-hat/wave64
```

The release carries `launcher\wave64.exe` prebuilt; from a clone, run
`launcher\build.ps1` once. Nothing is downloaded at run time.

**Run `wave64.exe` and it asks for what it needs, in order:** choose your
ScarlettPort folder, choose the folder holding your copy, then build
pipelines. Both choices are remembered per user. Everything the window does,
the scripts do too, so neither is a black box.

What the window cannot do for you is step 1 above — ScarlettPort is another
project under its own licence and release cycle, and fetching someone else's
binary on your behalf is not something this does. Nor can it skip the page
file and its reboot, or the preload. A fresh download is not one click away
from a good first run, and this README would rather say so.

### 3. Nothing else

No Vulkan runtime, no DXVK, no .NET, no Python, no Visual C++ redistributable.

DLSS and FidelityFX files are the one exception, and only if you ask for
upscaling or frame generation: `-Dlss` needs NVIDIA Streamline's DLLs
(`-StreamlineDir`) and `-FsrUpscale` needs AMD's FidelityFX ones
(`-FidelityFxDir`). Nothing here downloads either. Both paths are off unless
asked for, and neither has been run on this machine — see
[Does this work on NVIDIA?](#does-this-work-on-nvidia).

---

## Use

```powershell
# once, as Administrator, then reboot. Not optional.
.\profile\configure-pagefile.ps1

# build every known pipeline out of process, then stop. Takes a while.
.\profile\launch-wave64.ps1 -Preload -NoLaunch

# play
.\profile\launch-wave64.ps1
```

Nothing is baked into the scripts. The runtime is found via `-ScarlettDir`, then
`SCARLETT_DIR`, then the folder above this one, then a sibling `ScarlettPort`.
Your copy is found via `-GameDir`, then `SCARLETT_GAME_DIR`, then `game_dir` in
the runtime's `engine\scarlett.toml`, then a folder beside the runtime holding
the title executable. If neither resolves, the script says so and stops.

Other switches:

| Switch | What it does |
|---|---|
| `-Measure` | frame line and CPU log, to see where a frame goes |
| `-SeriesS` | tell the title it is on a Series S. A Series X is the default here since 0.3.11. The console is not a cosmetic setting: the title picks its resolution and its memory budgets from it, and as a Series S it is given 7,776 MiB in one range against a Series X's 10 GiB GPU-optimal plus 3.5 GiB standard, so it streams harder to fit. Use this if your pagefile is small — a Series X needs about 6 GB more commit |
| `-SeriesX` | accepted and ignored; a Series X is the default since 0.3.11. Kept so older command lines still run |
| `-CacheDir <path>` | runtime cache location; keep it on your fastest disk |
| `-ThinThreads <n>` | override the recording pool size, to A/B it |
| `-KeepRamGb <n>` | minimum working set kept in RAM for the title, in GB. Default: half of installed RAM. 0 turns it off. See below. |
| `-PipelineWaitMs <n>` | how long a frame may wait for a pipeline that is not built yet. Default: picked from whether a preload has been run. See below. |
| `-Capture` | save PNGs of presented frames into `profile\logs\captures`, so the picture can be looked at rather than described. Needs a runtime built with `--features diagnostics`. |
| `-GetD3D12` | fetch the D3D12 Agility SDK from Microsoft's NuGet package into the runtime's folder, if it is missing. The DLLs are not kept in this repository: upstream's own BUILDING.md says "do not commit these DLLs", and a repository whose protection is that it holds no binaries should not start holding one. |
| `-ListLazy` | leave a submitted host list without one until the title resets it. A memory candidate: each title list otherwise holds two command allocators at all times. **Off in the engine and unmeasured here.** |
| `-SpareBlocks <n>` | empty texture blocks kept ready, 64 MiB each. Default: 32 once a preload has filled the library, 16 before. |
| `-LowRam` / `-NoLowRam` | force the low-RAM profile on or off. It is chosen automatically below 24 GB of installed RAM, which catches a 16 GB machine without catching a 32 GB one. On, it tells the title it is a Series S, turns on the engine's adaptive give-back of buffers made ahead, and keeps a quarter of RAM resident instead of half. `-SeriesX` still overrides the console part, for anyone who would rather try it and see |
| `-StreamLog` | write a streaming log beside the run's other logs: one line per DirectStorage request with the file, the offset, the bytes, and the times it was enqueued, submitted, started and finished. Off unless given, and it writes a lot. It answers two things nothing else here does — which folders the title reads **during play** rather than merely opens at startup (a run opened all 81 of its files in the first 42 seconds and kept them open for twelve minutes, so the opens say nothing), and what a request's latency actually is, which is the direct measure of whether the source keeps up |
| `-LeanMemory` | **measured and shows no effect; kept only so the measurement can be repeated.** It cuts what the layer keeps in host RAM: the texture-copy cap drops to two thirds (so the sweep fires at all) and command allocators are retaken after 5 s instead of 30. Measured while playing, the process held 29,402 MB private of a 51,348 MB commitment with 1,006 MB of physical RAM free, and the host side carried 24,388 MB of that against the title's own 4,830 MB private plus 10,950 MB file-backed — so the console's 13.5 GiB budget is not what fills RAM. Of the host side, 4,639 MB was host copies of title memory sitting under a 5,436 MB cap that therefore let go of nothing. Measured since: nothing moved and the copies went up, because the cap governs a different bucket (70 MB in 21 copies) from the 4,639 MB it was aimed at. See [MEASUREMENTS.md](MEASUREMENTS.md#-leanmemory-measured-and-it-does-nothing) |
| `-GuardHot <ms>` | leave a block the title writes again and again open for this many milliseconds instead of making it read-only after every refresh. Off unless given; the engine A/Bs it at 50. A run here spent 19.8 ms a frame waiting for the guards and 15.9 ms changing protections — 35.7 ms of a 41.2 ms frame — with 334 blocks made read-only each frame, inside the 321–1,017 the engine reports. Not on by default because a resting block counts as written at every asking, so it is copied at each refresh that takes it: the opposite trade from `-NoFrontSift`, which is on. Which wins here is a measurement, not a guess. Nothing is missed either way — the engine states a resting block is read-only again at the first asking after its rest |
| **Everything above is also in the window** | Open **Settings** on the dashboard: each row says what the setting does and what it costs, choices are kept per user, and the window passes only what differs from the script's own defaults. You never have to type a switch. |
| `-CaptureWindow <spec>` | `<from>,<to>,<every>`. `from` and `to` are **seconds** after the world's first heavy frame, so a cutscene's shot lands at the same *time* in every run rather than the same frame. **`every` is a frame count, not seconds**: the engine's rule is `(from..=to).contains(&seconds) && n.is_multiple_of(every)`, where `n` is the frame number. `0,600,5` therefore means every fifth frame — about two PNGs a second at these frame rates, not one every five seconds. A run here wrote 836 images that way, which cost real frame time and made that run's own frame-rate figures worthless. Default `0,900,600`: roughly one a minute at 10 fps. The profile warns below one frame in 100. |
| `-SkipShaders` | skip shader translation |
| `-SkipWarm` | skip the pipeline warm-up after translation |
| `-NoPreread` | do not read the game's first files into Windows' file cache before it opens (wave64 X 0.3.0) |
| `-PrereadGb <n>` | at most this many GB of them, 6 by default, never more than half the free RAM |
| `-FrontSift` | sift out the refreshes known to copy nothing before the write watch is asked ahead. **Off**, as upstream has it. This was on here for one release, reasoned from the engine’s own words that without it “the asking ahead takes all of them”. The measurement disproved the reasoning — off: 1.40 ms sifting, 9.31 ms copying on the threads; on: 1.02 ms sifting, 12.51 ms copying — and the asking ahead covered **zero ranges either way**, so there was never any waste for the sift to remove. Kept so the measurement can be repeated elsewhere. Not a clean A/B: the second run was also a Series X with more refreshes in it (8,189 items against 7,863), so read it as no benefit found, not as a 3 ms cost |
| `-NoGpuDetile` | detile title textures on the PC instead of on the card. On the card by default here: upstream leaves it off, so every changed texture is walked element run by element run on the submitting thread. A run here measured 3.0–4.1 ms a frame for 14.6–31.5 textures on the PC and 0 dispatches on the card, with the card about 62% busy — 26.6 ms of a 41.2 ms frame. Only the layout’s address arithmetic moves; the PC still asks the write watch, hashes the memory and copies it whole. The engine states a unit test compares the two byte for byte, and that it handles linear and every mode without pipe or bank XOR, which were the only modes seen here (LINEAR, 4KB_S, 64KB_D). If the shader cannot be made the engine detiles on the PC anyway |
| `-NoPartialWritten` | stop re-reading a part-loaded texture every frame, back to the engine's every-30th-frame default. On by default here: the engine's own comment says a texture streamed into pages holding another's bytes keeps those bytes for up to 30 frames — "blocks of noise on the shirt of a close-up" — which at these frame rates is over two seconds. Costs frame time, because reading around unmapped pages is slow |
| `-NoMonitor` | do not write `logs\memory-*.csv` while playing |
| `-NoFileBacked` | keep the page pool on the Windows page file |
| `-FillTitle` | a CPU win upstream measures at ~30 ms of a 130 ms frame, with a documented stale-constant risk |
| `-NoLook` | turn the image-correctness switches off; debugging only |
| `-FastBoot` | skip logos and menus; testing only |
| `-RayTracing` | enable the structure builder. It prints a warning and should stay off: upstream calls it broken. |
| `-ShowAtOnce` | show a new texture without waiting for its upload to finish. Off by default: the neutral grey stands in for it meanwhile, a frame or less on average. On, that grey goes, and the card may read memory that is not there yet |
| `-MaxRamGb <n>` | the most RAM the game may occupy, in GB; 0 sets no limit (the default). Windows holds it: what does not fit goes to the page file, so the PC stays usable, and the game waits for the disk when it needs more than this at once. It lowers what sits in RAM, not what the game commits. Must be 0 or at least 4 |
| `-GuardRestUs <n>` | how long a guard rests, in microseconds, before the engine asks the write watch again. 0 keeps the engine's own default. Upstream measured 500 µs (about 1.0 ms a frame less on one PC, RTX 4070 / Ryzen 5 5600X / Series S) and then went back to 3,000 µs "until it is measured on more" — so 500 is a measured improvement looking for a second machine |
| `-CardAwake` | keep the card's clocks up between submissions with a never-ending compute job. Costs power and heat all the time. Off unless given |
| `-Relay <0\|1\|2>` | the relay's stage. 2 is the engine's own default and what this profile sends: a submission that reads title memory a flight's shaders may write waits only for the flights that declared that memory, not for everything in the air. 1 makes every such submission wait for everything — slower, and the conservative setting if a run is losing the device. 0 turns the relay off. Kept because two runs out of two with the world loaded ended with "host GPU device removed after 6 submissions sent ahead (effective relay mode 2)" — that names the relay, so the relay is what to vary. It does not show the relay is at fault |

<details>
<summary><b>Why frames freeze, and the trade-off behind the fix</b></summary>
<br>
Measured while playing the open world: **763 pipelines were built during play,
at `make_ms_each=307`**, on 8 workers, and 109 frames had draws dropped waiting
for one. That is what a freeze is here — the frame waiting for the driver to
compile a shader for scenery it has just reached.

`SCARLETT_PIPELINE_WAIT_MS` is the freeze/pop trade-off, and the most visible
setting in this profile. When a draw needs a pipeline that does not exist yet,
the frame waits up to this long; past it the draw is dropped and the object is
missing for a frame or two. 750 ms turns every one of those 763 builds into a
visible stall. 8 ms, which the profile this started from used, drops draws
before a worker can finish. The engine's default is 500.

So the launcher picks it from the state of the library: **200 ms once a preload
has been run** (almost every pipeline already exists, so waiting buys nothing),
**750 ms when nothing is prebuilt** (a half-empty picture is worse). Override
with `-PipelineWaitMs`.

The real fix is not a wait value, it is building those pipelines out of
process. The title writes down every pipeline it asks for, so playing further
grows the book: here it went from 47.99 MB to 53.17 MB in one session. The
launcher compares the book against the preload's ledger and says so when it has
grown. Run `-Preload` again and those builds stop costing frames.

The card budget follows the same logic. It is 70% of the card while the driver
still has to build pipelines in play, which needs card memory of its own, and
**78% once the library is warm**. Measured here, the texture queue sat at
10,538 MB of an 11,458 MB budget with 99 MB free in its blocks: textures were
being let go and uploaded again, and every re-upload is a read from the disk
the title lives on.

</details>

<details>
<summary><b>Keeping memory in RAM, and why the commit fix was not enough</b></summary>
<br>
The engine has `SCARLETT_KEEP_RAM_GB`, and its own comment describes a 32 GB
machine: "when the PC ran low, Windows cut its working set from 15 GB to 2 GB
at once and the game ran at half speed for minutes while it read its memory
back from disk."

That happened here. Free physical RAM fell to 451 MB with the process at
22,790 MB private, and the frame rate collapsed from 17.5 fps to 4.3, with a
759 ms frame. Note that free *commit* never fell under 35,000 MB during that:
the commit wall is fixed, and this is a different ceiling.

Two things follow, and the profile does both:

- `keep_ram()` is called from `play.rs`'s prepare, so it runs for
  `scarlett play` and **not** for `scarlett run`, which is the path this
  profile uses. Setting the variable alone does nothing. The launcher makes
  the same call on the child process itself.
- The texture cap is sized from physical RAM, not only from the commit limit.
  Sizing on commit alone was wrong: an 81,768 MB commit limit picked 8,192 MB
  of host texture copies on a machine with 32 GB of RAM. It is now the lower
  of the commit tier and a sixth of installed RAM, which gives 5,436 MB here.

</details>

<details>
<summary><b>What `preload` actually builds, and why it is iterative</b></summary>
<br>
`scarlett preload --all` runs `shaders` then `warm` over every pipeline in the
runtime's own book, each in its own process. The result is retained by the D3D12
and driver implicit shader cache, so the title does not stop to compile while
you play. Progress is recorded line by line in `warm-done.txt`, so it is
resumable: stop it and the next run continues from there.
`host-pipelines.bin` is the pipeline library, and it is written **once at the
end** rather than as it goes — so watching that file during a preload is how
you convince yourself nothing is happening when it is. Watch `warm-done.txt`.

Measured here: 88,578 pipelines warmed with none refused, then the library
saved in one step, 84 KB to 668 KB, holding 4,078 pipelines made plus 611
loaded, of which 1,450 are marked to start early. About 35 minutes in all,
1,224 s of it the library phase.

A driver or translator update invalidates the work. The book only ever contains
pipelines the title has already asked for, so this is iterative: play further,
the book grows, preload again. There is no catalogue of "all shaders" to build
ahead of time.

</details>

<details>
<summary><b>Security and privacy</b></summary>
<br>
- The scripts are PowerShell and readable end to end. Read them before running
  them; they change a system setting (the page file) and need Administrator for
  that one step only.
- `configure-pagefile.ps1` writes the new page file setting **first**, verifies
  it, and only then removes the others. The version this started from deleted
  every page file before creating the new one and used a WMI call that returns a
  generic failure on Windows 11 build 26300 — which left this machine with no
  page file configured at all.
- Nothing is downloaded, phoned home or uploaded. No telemetry.
- The launcher writes logs under `logs\`, which `.gitignore` excludes: they
  contain your paths and shader hashes derived from the title.
- `-ExecutionPolicy Bypass` appears in the documented commands because these are
  unsigned local scripts. If you would rather not, `Unblock-File` them and set
  the policy for your user instead.

</details>

---

## License

GPL-3.0-or-later, inherited from the engine this profile configures and from the
projects the settings were taken from. `LICENSE` is the licence text itself;
`NOTICE.md` carries the copyright, the provenance table and what must never be
published from the runtime's cache.

This repository contains no title code, assets or data, and no console SDK
material.
