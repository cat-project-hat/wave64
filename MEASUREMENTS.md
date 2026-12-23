# Measurements

One page, numbers only. Every figure here came out of a run on the machine in
[Measured on](README.md#measured-on); nothing is estimated, and where a figure
is quoted from elsewhere it says so. The reasoning lives in the
[README](README.md) — this file exists so a number can be linked to directly.

Each section names the switch that produced it, so a reading can be repeated.

## The streaming source

The title streams from whichever drive it is installed on. Random 64 KiB reads,
measured with the same test on both drives of this machine:

| Drive | Throughput | IOPS |
|---|---|---|
| WD4003FZEX (7,200 rpm mechanical) | 8.0 MB/s | 128 |
| ADATA LEGEND 800 (NVMe) | 97.9 MB/s | 1,566 |
| Xbox Series X (quoted, not measured here) | ~2,400 MB/s | — |

A 12× difference in IOPS is what a seek costs. The console never pays it.

### Per-folder latency, world loaded

From `-StreamLog`, grouped by the first two parts of each path. `ms/request` is
start to done, which is the figure that separates the drives.

| Read from | Drive | ms/request | Share of bytes |
|---|---|---|---|
| `data\ttdb` | NVMe | **2.55** | 59.3% |
| `pack\story000` | NVMe | **0.94** | — |
| `pack\core_bvh4` | NVMe | **1.61** | — |
| `levels.rpf` | mechanical | **23.97** | 28.1% |
| `packs.rpf` | mechanical | 22.60 | — |
| `anim.rpf` | mechanical | 31.12 | — |
| `navmeshes.rpf` | mechanical | 41.61 | — |
| `audio.rpf` | mechanical | 51.28 | — |

9.4× on the folder that carries 59.3% of the bytes. 86.60 GiB was moved to the
NVMe behind directory junctions (`data` 56.82 GiB, `pack` 29.78 GiB, 67 files)
with `scripts/stream-on-nvme.ps1`.

`levels.rpf` is 70.92 GiB and stayed on the mechanical drive: there was no room
for it. That is a hardware limit on this machine, not a software one.

## Detiling on the graphics card

`SCARLETT_GPU_DETILE`, on by default here, `-NoGpuDetile` to turn it off.

| | Off | On |
|---|---|---|
| CPU cost a frame | 3.02–4.08 ms | **0.26 ms** detiling + 0.72 ms copying |
| Textures a frame | 14.6–31.5 | 13.6 |
| Dispatches on the card | 0 | 90 |
| Refused | — | 0 |
| Submitting thread | 63.5 ms | **56.5 ms** |

## Frame time

`-Measure`, without `-Capture`. Saving frames costs frame time, so a run that
captures cannot measure one.

| | |
|---|---|
| Frame rate | 7.1 to 16.7 fps |
| Frame time | 60 to 141 ms |
| **On the graphics card** | **0.1 to 9.4 ms** |
| Preparing, on the CPU | 30 to 93 ms |
| Copying back | 7 to 23 ms for 1.2–1.9 MB |
| Draws a frame | 681 to 5,552 |

The card is not the bottleneck and never was in any run here. At 1.6 MB, 21 ms
of copying back is waiting, not bandwidth.

### On foxhound, with the pipelines warmed: the title's own 30 fps cap

The table above is ScarlettPort. The same title on foxhound, world loaded,
after `victory.exe warm --used` had compiled the 2,079 pipelines the game
draws first, with the BCPack tables in place — the engine's own counter, 49
samples:

| | |
|---|---|
| Frame rate, median | **30.0 fps** |
| p90 | 30.2 fps |
| Maximum | 32.3 fps |
| Minimum | 0.8 fps (startup) |
| Frame time at the median | 33.3 ms |

`30.0 fps, 33.3 ms/frame` is **the title's own cap, not a limit of the
machine.** Without a title profile foxhound cannot unlock 40 or 60, so the
game runs at the console's 30. What is left to see is the preparing cost
inside those frames, which reached 12.6 ms on some of them (11.7 ms of copies
for 17.9 MB).

Three things changed at once between the two tables — a different runtime, a
warmed pipeline cache, and the BCPack tables — so this is **not** an
attribution of the gain to any one of them.

### Page guards, the largest single cost

Blocks of title memory made read-only each frame so writes to them can be
noticed. Measured in the same run, with `SCARLETT_GUARD_HOT` off:

| | |
|---|---|
| Blocks made read-only a frame | 493 |
| Waiting for the guards | 23.7 ms |
| Changing protections | 20.4 ms |
| **Total** | **44.1 ms a frame** |

`-GuardHot <ms>` leaves a block the title rewrites constantly open instead.
The engine's own trade-off against it is that a resting block counts as written
at every asking, so it is copied at each refresh that takes it.

Measured at 50 ms, over every frame of both runs that made 200 blocks or more
read-only. The two scenes are not the same, so the honest comparison is the
cost per block, not the total:

| | Off (344 frames) | `-GuardHot 50` (102 frames) |
|---|---|---|
| Blocks made read-only a frame | 443 | 592 |
| **Left open by the runtime** | **19.0** | **29.2** |
| Waiting for the guards | 21.8 ms | 28.0 ms |
| Changing protections | 17.1 ms | 20.4 ms |
| Total a frame | 38.9 ms | 48.4 ms |
| **Per 100 blocks** | **8.77 ms** | **8.18 ms** |

6.7% less per block, which is inside the spread of two different scenes, so
read it as no effect shown rather than as a gain. The reason is in the row that
matters: at 50 ms the runtime leaves **29 of 592 blocks open, about 5%**. The
lever barely engages, so it cannot move a 44 ms cost. Whether a much larger
value engages it is untested; 50 is the value the engine itself A/Bs.

## Flickering scenery

Scenery that flickers between levels of detail is, mechanically, a texture let
go and read from disk again. The engine counts both halves of that, so it can
be measured rather than judged by eye.

Over the two runs above, with the world loaded:

| | Control run | `-GuardHot 50` run |
|---|---|---|
| Textures let go under card pressure (`SCARLETT_SLOT_EVICT`) | **0** (0 MB) | **0** (0 MB) |
| Slots put back to waiting | **0** | **0** |
| Texture copies let go under host pressure | **0** (0 MB) | **0** (0 MB) |
| Textures uploaded again | 31 | 23 |

The eviction counters are zero, sampled 82 times across the control run. Not
low — zero. Nothing was let go for lack of room, so nothing was re-read from
disk for that reason, which is the flicker this project set out to remove.

The re-uploads that do happen have a different cause, and the engine names it:
*a texture picked by index changed after its upload with nothing to tell of
it*. Their sizes say what they are:

| Bytes | What that size is | Occurrences |
|---|---|---|
| 8,294,400 | 1920 × 1080 × 4 | 3 per run, same slots both runs |
| 2,211,840 | 1920 × 1152 × 4 | 6 per run, same slots both runs |
| 176,128 | a 172 KiB texture | 5–10, one or two slots |

Slots 11670–11678 appear identically in both runs. At full-screen sizes these
are render targets, not scenery, so they are not what a flickering tree is.
What is left is one or two small textures re-uploaded five to ten times in a
run.

Measured this way rather than by comparing screenshots: PNG size per frame was
used earlier as a detail proxy and it is a weak one, since it cannot separate a
missing texture from a darker scene.

## Memory

Run `20261202-234207`, while playing. Read from the process's own address space,
not from Task Manager.

| | |
|---|---|
| Private | 29,402 MB |
| Committed | 51,348 MB |
| Resident | 18,843 MB |
| Physical RAM free | 1,006 MB |
| Address regions | 104,908 |

Where it sits:

| | Private | Mapped |
|---|---|---|
| Console addresses (the title's own) | 4,830 MB | 10,950 MB |
| **Host addresses** (the layer, the driver) | **24,388 MB** | 11,178 MB |

So the console's own 13.5 GiB budget is not what fills RAM. The host side is.
Of those 24 GB, the named buckets cover about 5 GB:

| | |
|---|---|
| Host copies of title memory | 4,207 blocks, 4,639 MB |
| Shader containers | 19,114, 188 MB |
| Translated shaders | 3,243, 120 MB |

The rest is the layer's heap and the driver's command memory, and it grows with
host command lists: 2,459 of them at that point, climbing by about nine a second.

### `-LeanMemory`: measured, and it does nothing

It lowers `SCARLETT_TEXTURE_SOFT_MB` to two thirds and retakes command
allocators after 5 s instead of 30. Measured with the world loaded, 1,427 to
1,448 draws a frame:

| | Control | `-LeanMemory` |
|---|---|---|
| Private | 29,402 MB | 29,253 MB |
| Committed | 51,348 MB | 51,458 MB |
| Address regions | 104,908 | 98,791 |
| Host-address private | 24,388 MB | 24,232 MB |
| **Host copies of title memory** | 4,207 blocks, 4,639 MB | 4,378 blocks, **4,992 MB** |
| Physical RAM free | 1,006 MB | 830 MB |

Nothing moved, and the copies went **up**.

The reason is an error in how the earlier entry above read the log, and it is
worth stating plainly because the switch was built on it. The cap was applied —
the profile printed `Texture RAM cap 3624 MB` — and the copies it governs then
sat at **70 MB in 21 copies**, which the log calls *copies of textures the
title fills that the host copied into*. The 4,639 MB figure is a different
bucket, *host copies of title memory*. The cap was never going to touch it at
any setting, so lowering the cap could not reduce anything.

The allocator half moved the region count 5.8% and host private 0.6%, which is
inside the variation between two runs.

The switch is kept, opt-in and off by default, so the measurement can be
repeated elsewhere. **It is not a memory saving.**

### Where the 24 GB probably is: the card's own memory

Not measured yet, but the arithmetic is specific enough to be worth writing
down and testing.

WDDM charges a process's video-memory allocations to its commit, so the card's
memory counts against RAM plus the page file. XCL's notes record hitting
exactly this, with their own figures. In the same run as the table above:

| | |
|---|---|
| Texture queue in use on the card | 13,414–13,424 MB |
| Against a line of | 13,145 MB |
| Card budget (`SCARLETT_VRAM_BUDGET_MB`) | 13,913 MB |
| Host-address private | 24,388 MB |
| Named host buckets (copies 4,639 + containers 188 + shaders 120) | ≈ 4,947 MB |
| **Left over** | **≈ 19,441 MB** |

The card's 13.4 GB plus a few GB of the layer's heap, stacks and the driver's
command memory accounts for that remainder closely. If it holds, the card's
memory is not free on this machine: it is taken twice, once on the card and
once against the 32 GB of RAM, which is why the process sits at 51 GB committed
with 1 GB of physical RAM free.

`-CardBudgetMb <n>` exists to test it. The figure to watch is *host addresses …
private* in the process memory line, which should fall by about as much as the
budget does. The cost would be texture residency: a smaller budget means more
streaming, and the streaming latency table above says what that costs on each
drive.

#### Measured: it works, by a third of what was predicted, and it costs

Two runs of the same script, same release, same flags but for the budget,
sampled at the same process ages. **At the menu and intro only** — nobody was
at the controls, so these are not the world-loaded figures of the table above
and must not be compared to them.

| Process age | Default budget (13,913 MB) | `-CardBudgetMb 8192` |
|---|---|---|
| ~20 s | 12.09 GB committed | 11.77 GB |
| ~32 s | 13.98 GB | 12.04 GB |
| ~45 s | 13.95 GB | — (title suspended) |

The budget fell by 5,721 MB and host commit fell by **1.94 GB**, about a third
of it. So the direction of the hypothesis holds — card memory does count
against host commit here — but the prediction above, that commit "should fall
by about as much as the budget does", was **wrong**. Most of a budget is
headroom that was never committed.

And it costs. With 8,192 MB the texture queue reached its line in 54 s:

```
4274 MB in use - 0 MB free in texture blocks + 850 MB kept for card copies
of title buffers + 2575 MB kept for render targets = 7699 MB against a line
of 13145 MB... no room, new textures wait
```

**`no room, new textures wait`**, which never appeared in the default run (0
occurrences against 1). The reason is in the breakdown: of the 7,424 MB line,
**3,425 MB is not textures** — 2,575 MB of render targets and 850 MB of card
copies, both unchanged between the two runs. Textures in use were nearly the
same either way (4,274 MB against 4,472 MB). The cap takes its 5.7 GB entirely
out of headroom, and on a 16,337 MB card that headroom is what the streaming
runs on.

The switch is therefore real but narrow: worth it on a card small enough that
the host is starved anyway, wrong on a card with memory to spare. The script
now says so when the budget is under 60 % of the card.

## What did not pay

Measurements that disproved a change are kept here, because a switch that does
nothing is worth knowing about.

### Sifting the front of the list

`SCARLETT_FRONT_SIFT`. It was on by default for one release here, argued from
the engine's own note. Then measured:

| | Off | On |
|---|---|---|
| Sifting | 1.40 ms | 1.02 ms |
| Copying on the threads | 9.31 ms | 12.51 ms |
| Ranges asked ahead | **0** | **0** |

The sift exists to lighten the asking ahead, and the asking ahead covers zero
ranges here either way, so there was never any waste for it to remove. Turned
back off, as upstream has it; `-FrontSift` repeats the measurement elsewhere.

The copying figures are **not** a clean A/B — the second run had more refreshes
in it (8,189 items against 7,863). Read them as no benefit found, not as a 3 ms
cost.

## Another runtime

The same title under XCL instead of ScarlettPort. Read from XCL's own log, which
has **one error line in 4,548 seconds** — the run did not crash and did not hit
an incompatibility.

It reports Xbox Series X (anaconda), 13,824 MiB of title memory, mode advanced,
and does its shader work in two phases:

| Phase | Result |
|---|---|
| Translating console shaders | 26,285 of 26,503 records (**99.2%**) |
| Fallbacks to the HLSL path | 661 |
| Building pipelines on the driver, 12 workers | 23,703 of 26,503 (**89.4%**) |
| Outcome | the preparation was **cancelled**, not failed |

Both fallback causes are wave64-related: *wave64 VS / PS in 32-lane waves: a
read of lanes 32–63*, and *graphics v_writelane spill needs the HLSL path*.

The second phase is the cost. It was already at 22,209 pipelines after 718 s,
then took 3,830 s more to reach 23,703 — **1,494 pipelines in 64 minutes, about
0.39 a second**. At that rate the remaining 2,800 are another two hours or so.
All 12 workers then exited with code 1 within 0.1 s of each other and the
preparation reported cancelled, which is what the parent process going away
looks like, not twelve independent failures.

So there is **no evidence here that XCL cannot run this title**, and the earlier
claim in this repository that it failed was wrong. What it needs is a one-time
pipeline build of a few hours, run to completion out of process — XCL documents
that as `xcl shaders <pack> --precompile --pipelines`, with `XCL_PIPELINE_THREADS`
setting the worker count. That is the same shape as this project's own pipeline
warm step. **Not yet run to completion, so no image and no frame rate.**

## Pipeline compilation, on a foxhound release

The cache folder's record held **83,558 pipelines** the title had created,
2,079 of them drawn first. `victory.exe warm` reported `0 made before` for the
current translator-and-driver key: none was compiled, so every one was being
compiled the first time it was drawn, mid-play.

`victory.exe warm --used`, the 2,079 drawn first:

```
2041 made in 183 s (0 have no host pipeline, 0 ended their process);
ms each: median 81.9, p90 2829.1, p99 13648.9, most 96415, sum 2276 s
```

| | |
|---|---|
| Wall time | 183 s |
| Work done | 2,276 s (12.4x, 8 processes of 2 threads) |
| Failed | 0 |
| Median | 81.9 ms |
| p90 / p99 | 2.83 s / 13.65 s |
| Worst | 96.4 s |

The median is cheap; the tail is the stutter. A p99 of 13.6 s and a worst case
of 96 s are what a first run pays while the frame waits. Compiling only the
2,079 first-drawn takes three minutes and covers the start; the full 83,558 is
hours and has to be redone after a driver update.

The `pipelines` table generated from that same record (50,328,705 bytes) read
back as `83558 listed, 83558 in the record already, 0 added`. It gained
nothing, as it must: it was written from the record it was then compared to.

## Refreshing the title's buffers on foxhound

The engine reports, per frame, what the write watch and the guards cost it.
244 samples from the world-loaded run, each line reading `by the write watch
or the guards <n> refreshes, <x> MB looked at, <y> MB copied, <z> ms`:

| | ms | MB looked at | MB copied | refreshes |
|---|---|---|---|---|
| Minimum | 0.02 | 151.4 | 0.0 | 1 |
| **Median** | **0.94** | 165.3 | 4.3 | 1 |
| p90 | 33.93 | 3,045.0 | 36.9 | 720 |
| Maximum | 575.73 | 800.9 | 461.3 | 969 |

**These totals are sums over threads, not wall time in a frame.** foxhound
changed its own wording on 2026-12-03 to say so of the pipeline waits
(*"say the per-frame total is a sum over threads"*), and the arithmetic
agrees: a frame reported at 33.3 ms cannot contain 37 ms of anything
sequential.

Two things follow, and both correct earlier statements here:

- **The refresh is not a steady cost.** Half of the frames spend under 1 ms on
  it. It spikes: the p90 is 33.93 ms over all threads, and the worst sample
  looked at 800 MB and copied 461 MB across 969 refreshes.
- **Putting the guards down is not the expense.** `asking the write watch and
  the guards` measured 0.5 ms median over 105 samples, 8.9 ms at worst. The
  engine's own words for where the time goes are *"the rest is reading,
  hashing and detiling"*.

The 38.9-44.1 ms a frame recorded under *Page guards, the largest single
cost* above is a **ScarlettPort** figure and does not carry over to foxhound.

## larp-amd against foxhound, on this machine

First run of a third runtime through this profile: `iceboerg00/larp-amd`
amd-4.6.1, unpacked from its 121 MB release, driven by `launch-wave64.ps1`
with `-SkipShaders -SkipWarm`. Both runs on the RX 6900 XT described below,
both at the title's own output with no upscaler and no title profile.

| | foxhound | larp-amd |
|---|---|---|
| Frame-rate samples | 49 | 260 |
| Median | 30.0 fps | 30.0 fps |
| p90 | 30.2 | 30.0 |
| Maximum | 32.3 | 30.3 |
| Minimum | 0.8 | 16.5 |
| **Under 25 fps** | **17 samples, 34.7 %** | **1 sample, 0.4 %** |
| **Under 15 fps** | **13 samples, 26.5 %** | **0** |

Both sit on the title's own 30 fps cap. The difference is the floor: foxhound
spent a third of its samples under 25 fps and a quarter under 15, larp one
sample out of 260 and none under 15.

Host commit, sampled every 60 s once larp had finished compiling:

```
 714s 11.09 GB    894s 11.68 GB   1074s 12.58 GB   1254s 12.95 GB
```

Still climbing at the end, toward foxhound's ~14 GB rather than away from it.
**An earlier reading of 9.25 GB at 191 s was simply early** and is not
evidence of a smaller footprint; PortWatch's 12 GB figure for this build is
not reproduced or refuted here.

### Withdrawn: the two runs were not drawing the same thing

The frame-rate table above is kept for the record, but **it does not compare
the two runtimes.** Draws per frame, over the whole of each run:

| | foxhound | larp-amd |
|---|---|---|
| Median | 13 | 5 |
| p90 | **6,481** | 13 |
| Maximum | **7,063** | 51 |

foxhound was drawing the world. larp never got past a menu: 502 samples and
it never once exceeded 51 draws in a frame, with a median of 5. A screen with
five draws on it does not drop frames, so **larp's 0.4 % under 25 fps is not
evidence of smoothness**, and foxhound's 34.7 % was measured while it drew
six thousand.

Host commit tells the same story the other way. Left running, larp reached
**17.23 GB at 2,561 s**, above foxhound's ~14 GB, and PortWatch's 12 GB
figure for this build is not reproduced here either.

What is left standing from the larp run:

- it starts, it is detected, and it holds the title's 30 fps cap;
- of the 71 settings this profile computes, **5 reached it**. The other 66
  are not among its 188 switches;
- it compiled 9,426 pipelines during the run and reached `0 being made`.

A real comparison needs both runtimes drawing the same world, and neither of
these two runs did that.

### What the idle run did measure: larp holds five cores doing nothing

Left on that menu for 43 minutes, with its pipelines finished (`0 being
made`) and five draws a frame, larp reported almost no work of its own:

```
30.0 fps, 33.3 ms/frame (1.4 ms preparing: copies 0.0 ms 0.0 MB;
0.0 ms on the GPU; 0.0 ms copying back 0.0 MB), 5 draws/frame
```

Measured against the process at the same moment:

| | |
|---|---|
| CPU over a 20 s window | **5.03 cores, continuously** |
| CPU averaged over the whole run | 6.9 cores |
| Host commit at 2,616 s | 17.57 GB, **still climbing** |
| Commit when stopped | 18.16 GB |

**1.4 ms of accounted work a frame, five cores burning.** The time is going
somewhere the engine does not report — spinning worker threads is the obvious
candidate, but that is a guess and is not measured here.

Its frame pacing over the same stretch is the best this repository has
recorded, which makes the cost harder to dismiss as a broken run:

```
times between presents over 154 frames: shortest 31.2 ms, median 33.5,
95th percentile 35.0, 99th 35.3, longest 35.6; change from one to the
next: median 1.9 ms, 95th percentile 3.4, largest 4.4
```

For a goal of *costing the user as little as possible*, a menu that holds
five cores and grows past 18 GB is the single worst number in this file. It
is one run, on one machine, with 5 of 71 settings delivered.

### foxhound at a menu, measured the same way

The one comparison these two runs can honestly support: both at a menu,
neither drawing a world, CPU taken over a 20 s window on the process itself.

| At a menu | foxhound | larp-amd |
|---|---|---|
| **CPU, 20 s window** | **3.14 cores** | **5.03 cores** |
| Draws a frame (median) | 10 | 5 |
| Host commit | 13.09 GB at 47 s | 17.57 GB at 2,616 s |

**foxhound idles at about 60 % of larp's CPU** while drawing twice as much.
Neither is cheap: three cores to hold a menu is still three cores.

The memory column is **not** a fair comparison and is kept only because
leaving it out would hide what was seen: the two were sampled 43 minutes
apart. foxhound's commit plateaus near 14 GB in every run here, so 13.09 GB
at 47 s is close to its settled figure; larp was still climbing at 17.57 GB
and reached 18.16 GB before it was stopped.

The CPU column has its own limit: foxhound suspends itself after about 54 s
with nobody at the controls, so its window sits inside its first minute and
may still carry startup work. larp's was taken after 43 minutes of running.
If anything that bias favours larp.

> **Superseded on 2026-12-08.** That caveat was right, and the figure was far
> too high. Re-measured properly below: foxhound's steady state at a menu is
> **0.23 cores**, not 3.14. The 3.14 was startup work.

### wave64 X 0.1.0, 2026-12-23

RX 6900 XT, Ryzen 7 5700G, 32 GB, game on a SATA hard disk, Series X profile,
ray tracing off. Unattended runs into the opening cutscenes, 2 to 3 minutes each.

| Run | What differs | fps median | Upload memory waited for |
|---|---|---|---|
| 215748 | pipelines voided by a driver update | 0.2 | |
| 220713 | pipelines prepared first, scratch memory follows use | 17 | 9,233 times, 7.5 s |
| 221530 | the same with `VICTORY_SCRATCH_ADAPT=0` | 18 | 78,526 times, 58.0 s |
| 222214 | scratch memory follows use, indirect light profile | 16 | 14,209 times, 10.5 s |

- The scratch change removes most of those waits. It shows **no gain in frame
  rate** here: they are on list threads, the scenes differ from run to run
  (medians of 1,297 to 2,536 draws), and one run each proves nothing at 1 fps.
- **RAM is not lower** with the scratch change: 16.8 GB resident at the end of
  220713.
- **What holds the RAM** (223746, no limit, fps median 17 over 181 s): 18 to
  20 GB resident in the world, down to 0.5 GB of the PC's memory free. The title asks for about 13.8 GB itself, as on a
  console, where its textures are not held a second time on a card.
- **With `-MaxRamGb 8`** (224310, engine 0.1.0, so Windows alone choosing):
  8.0 GB resident, 27.5 GB committed. Over the first minute of the same
  cutscenes, 12 samples each: median 20 fps against 21 without a limit.
  Stopped there: too short to say what it costs later, or in play.
  0.2.0, which chooses the pages itself, has not been run in the game.
- Ground missing and cars with few polygons remain in the cutscenes. The likely
  cause is streaming from the hard disk; not tested on an SSD.

### AnyXboxX at a menu, in its steady state (filed as foxhound at first)

> **Corrected on 2026-12-23: every run of 2026-12-08 from 17:14 on was
> AnyXboxX's `victory.exe` (built 2026-11-28), not foxhound.** The launcher
> called both "VIctory / foxhound". Their GPU sources differ in some 150 files.
> So, below and in the two sections after this one:
>
> - the 0.23 cores are AnyXboxX's, and foxhound's menu cost is still unknown;
>   the "21x less than larp" ratio is withdrawn;
> - `CARD_AWAKE` was **on**: this profile sent it. It is opt-in now;
> - the lost device and the shader that does not translate are AnyXboxX's.
>   foxhound's logs here have neither, over 197 reports in the world, so the
>   32 KiB limit is **not** a ceiling "no switch changes": it is one
>   translator's gap;
> - the world did load there twice, at up to 1,856 draws a frame, and the device
>   was lost both times.

The run above was sampled inside its first minute. This one was left running
and sampled twice, 25 s each, after it had settled; the title was **not**
suspended (no suspend line in the log) and was producing frames throughout.

Conditions, all read from the same run (`run-20261208-172418`): layer
`victory.exe` from AnyXboxX's `third_party/victory`, the full wave64 profile
with `-SkipShaders -AmbientShape`, 53 settings delivered as `VICTORY_*`,
console profile `series-x`, **30.0 fps at 13 draws/frame** — a menu.

| At a menu, 13 draws/frame | Window 1 | Window 2 |
|---|---|---|
| CPU over 25 s | **0.23 cores** | **0.24 cores** |
| Threads in the process | 141 | 138 |
| Threads that used any CPU | 27 | 40 |
| Hottest single thread | 0.054 cores (23.2 %) | 0.059 cores (25.0 %) |
| Top 8 threads' share | 84.3 % | 74.7 % |
| Working set | 4,586 MB | 4,580 MB |
| Private bytes | — | 9,486 MB |

**Every thread that used CPU was in a `Wait` state at both samples** —
`UserRequest`, `ExecutionDelay` or `Unknown`, never `Running`. Nothing is
spinning. That matches the source: foxhound's worker pools wait on condvars
(`Pool` in `victory-gpu/src/land.rs` holds `more` and `idle` as `Condvar`),
so an idle pool costs nothing. `VICTORY_CARD_AWAKE`, which *would* spin — 64
threads counting on a compute queue to keep the card's clocks up — is off by
default and left off.

So the honest comparison at the same state, same machine:

| At a menu | foxhound | larp-amd |
|---|---|---|
| CPU | **0.23-0.24 cores** | 5.03 cores |
| Working set | 4.6 GB | 18.16 GB when stopped |

About **21x less CPU** for the same thing. The larp figure is still from a
different session and is not re-measured here, so that ratio carries larp's
measurement error, not foxhound's.

What this does **not** say: nothing here is a world. 13 draws a frame is a
menu, and the costs that matter — page guards, texture eviction, pipeline
stalls — are all zero or near zero at a menu. This figure sets a floor, and
the floor turns out to be cheap.

### What actually stops the world loading here, and it is not the controls

The section below was written before the keyboard was tried. Trying it changed
the answer, so this comes first.

**Input does reach the title.** Two things had to be right, and the first
attempt had both wrong:

- The process's `MainWindowHandle` is the **overlay** (`NeptuneOverlay`), not
  the window that takes input. Enumerating the process's top-level windows
  found the render window: class `sgaWindowClass`, title
  `AnyXboxX | 30 fps 33.3 ms/frame 11 draws/frame` -- a live readout, which is
  also the cheapest way to watch a run.
- The engine's log says `keyboard mapping of the stand-in pad layout=Scancode`
  and it reads the keyboard with `GetAsyncKeyState` *"while our process has
  focus"*. A `keybd_event` with `scan = 0` sends nothing it can match.
  `MapVirtualKeyW` gives Enter's scan code, `0x1c`.

With the right window focused (`foreground 0x1f045a belongs to pid 6636 (ours
is 6636)`) and the right scan code, Enter -- which the engine maps to the
gamepad's A button (`FALLBACK_BUTTONS`, `(0x0D, A)`) -- **did** change the
run: the readout went from a steady 30 fps to 18, 16, 14 and back over the
next minute. Something was working. `profile/press-a.ps1` is that tool.

**It still never reached the world, and the run ended with the GPU removed.**
Draws per frame stayed at 10-13 throughout. Two lines from
`run-20261208-173411`, quoted whole:

```
WARN victory_gpu::pipeline: shader does not translate; its pipelines' draws
are dropped stage="compute" hash=6b82bc7d22016cb5
error=converter shader.dxil v1: GFX10 code at 0x0: compute LDS and wave
exchange exceed D3D12's 32 KiB limit is not supported
```

```
ERROR victory_gpu::host: host GPU device removed after 6 submissions sent
ahead (effective relay mode 2) of 47 lists; no breadcrumbs ... (0x887A0007)
```

The first is at 16:34:18, the second at 16:39:31. **Five minutes apart, and
nothing here shows one caused the other** -- the first says draws are dropped,
not that anything crashes. Both are recorded because both are what the run
produced.

The first one matters on its own, and it is a ceiling rather than a bug: one
of the title's compute shaders wants more than 32 KiB of LDS plus wave
exchange. D3D12 caps compute shared memory at 32 KiB per group, while the
console's GFX10 hardware allows more, so that shader cannot be expressed in
D3D12 at all. foxhound's answer is to drop its pipelines' draws, which is the
only answer available. No switch changes it and no PC is fast enough to avoid
it.

So the honest statement of the blocker, after testing rather than assuming:
input works, one compute shader cannot be translated at all, and the run
ended with the device removed. Whether a human at the controls would get
past this is **not** established either way -- what is established is that
the earlier claim ("blocked only because nobody is playing") was too
confident.

### Why the remaining measurements need somebody at the controls

This was tested rather than asserted. `-SkipIntro` was added, which passes the
title's own `-skipToIIS` -- the argument larp's `bin/launch.ps1` sends by
default -- through the engine to the title. Every layer in this family takes
title arguments the same way: `apps/victory/src/main.rs` declares
`#[arg(last = true)] title_args` and hands them on through `set_title_args`,
and `victory-hle/src/modules/kernel.rs` builds the title's `argv` from them.

**It arrives, and it does not help.** The running process's command line,
read from `Win32_Process` during the run:

```
victory.exe run "...\game_scarlett_master.exe" --execute --console series-x -- -skipToIIS
```

The log confirms the title asked for its arguments (`the title's arguments`,
once). The screen did not move: 30.0 fps at 13 draws/frame for the whole run,
the same as without it. `-skipToIIS` is larp's launcher's argument for its own
title build; this one does not act on it, at least not at this screen.

**And the same log says there is nothing there to measure.** From
`run-20261208-172931`, the overlay and the per-frame lines:

| At that screen | |
|---|---|
| Frame | 30.0 fps, 33.3 ms, of which 0.3 ms preparing |
| GPU | *"nothing of ours queued 32.6 ms (the card about 2% busy)"* |
| Overlay | `cpu 21%, gpu 18%, ram 17.8/31.9 GB (process 4.5), vram 1.8/15.2 GB` |
| Texture queue | 0 slots, 0 due |
| Host copies on the card | **1 copy, 174 MB** |
| Writes behind the guards | 0 since the start |

One texture copy. Zero guarded writes. A card 2 % busy. The flicker counters
(`neutral texture in the place of one not there, in the last second`) emitted
**nothing at all** over the run, and the guard-rest A/B logged no switch,
because `rest()` is reached lazily and the guards are never used here.

So the two open measurements -- the flicker count before and after
`-TextureAwayMs` / `-TextureRoomPercent`, and the `-GuardRestAb 500:3000`
comparison -- are not blocked by missing tooling or an unknown switch. They
are blocked because nothing is being drawn, and that is now a measured
statement rather than a guess.

(Also worth separating, since this file has conflated them before: at that
screen the **process** held 4.5 GB while the **system** was at 17.8 GB of
31.9. The profile pins at least 16 GB of title memory in RAM, so a system
figure is not a process figure.)

## Corrections

Figures published here and later found wrong, with what replaced them. They are
listed rather than deleted.

| Claimed | Actually |
|---|---|
| foxhound idles at 3.14 cores at a menu | 0.23-0.24 cores over two 25 s windows in its steady state. The 3.14 was sampled inside its first minute and was startup work; the entry carried that caveat and the caveat was right |
| `levels.rpf` is never opened | It is opened, and is 28.1% of bytes read. The claim came from the error log's `file opened` lines, which do not cover every handle |
| A 566 ms queue wait was worker starvation | All requests in one submitted batch share a timestamp, so the last one served shows the whole batch's drain time |
| `SCARLETT_FRONT_SIFT` should be on | No benefit found; reverted to upstream's default |
| `-CaptureWindow`'s third number is seconds | It is a frame count. `0,600,5` wrote 1,417 files and 2.5 GB during one session, and made that run's own frame figures unusable |
| XCL failed on this title: workers exited 1, `0x2`, no image | Its log holds one error in 4,548 s. It translated 99.2% of shaders and built 89.4% of pipelines; the preparation was cancelled, and all 12 workers exiting within 0.1 s is a parent going away, not a failure. The run was never completed |
| XCL translated 26,400 of 26,503 shaders, 432 fallbacks | 26,285 of 26,503 and 661 fallbacks. The earlier figures were read mid-run |
| `SCARLETT_TEXTURE_SOFT_MB` caps the 4,639 MB of host copies of title memory, and never fired | It caps a different bucket, *copies of textures the title fills that the host copied into*, which held 70 MB in 21 copies. It did not fire because it is far above that bucket, and no setting of it would have reduced the 4,639 MB. `-LeanMemory` was built on this misreading and shows no effect |

### One pass with the 8 GB limit, wave64 X 0.2.2 (run 232730)

One run, stopped by hand after two minutes in the world, against run 223746 (wave64 X
0.1.0, no limit). Not an A/B: the engine and the limit both differ.

| | no limit, 0.1.0 | 8 GB, 0.2.2 |
|---|---|---|
| RAM held by the game | 18 to 20 GB | 8.0 GB |
| fps, median of the first two minutes in the world | 18.2 | 17.2 |
| from the first frames to the world | 1 min 20 s | 3 min 30 s |
| kernel time asking what the title wrote | about 4 ms a frame | about 4 ms a frame |

- The limit costs little frame rate here, but Windows counted 27,000 to 42,000 page
  faults a second, and the game still commits 26 GB.
- The slower loading has no proven cause: the limit, or files that were no longer in
  Windows' cache.
- The nearer askings of 0.2.2 show no gain in the game; theirs was in a benchmark only.
- `victory preread` alone, 200 MB of `levels.rpf` on the hard disk: 1.7 s, then 0.1 s
  from the cache. Its effect on loading the game is not measured yet.
