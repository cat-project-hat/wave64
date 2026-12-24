# wave64 - an AMD-dedicated profile for the ScarlettPort runtime.
# Tuned for RDNA 2 with 12 GB of card memory or more, and 32 GB of system RAM.
#
# Usage: .\launch-wave64.ps1 [-GameDir <folder>] [switches]
#
# Switches:
#   -GameDir <path>      the folder holding the title executable (see below)
#   -ScarlettDir <path>  the ScarlettPort checkout (see below)
#   -CacheDir <path>     runtime cache; keep it on your fastest disk
#   -Preload             build EVERY known pipeline before starting, out of the
#                        game process. Long, resumable, and the single most
#                        useful thing you can run. See "Preload" below.
#   -NoLaunch            stop after the shader/preload step
#   -Measure             frame line + CPU log, to see where a frame goes
#   -Capture             save PNGs of presented frames into profileogsptures
#   -CaptureWindow spec  <from>,<to>,<every>: from and to are SECONDS after the
#                        world starts, every is a FRAME COUNT, not seconds
#   -SpareBlocks <n>     empty texture blocks kept ready, 64 MiB each
#   -SeriesS             Series S profile (less memory, the title asks for less)
#   -SkipShaders         skip shader translation
#   -SkipWarm            skip the pipeline warm-up after translation
#   -NoPreread           do not read the game's first files into the cache first
#   -PrereadGb <n>       at most this much of them (6)
#   -WarmAll             warm every recorded pipeline, not only the ones the
#                        title draws first (hours instead of minutes)
#   -ThinThreads <n>     override the recording pool size, to A/B it
#   -KeepRamGb <n>       minimum working set kept in RAM for the title, in GB.
#                        Default: half of installed RAM. 0 turns it off.
#   -FillTitle           opt-in CPU win with a stale-constant risk (see below)
#   -NoFileBacked        keep the page pool on the Windows page file
#   -NoLook              turn the image-correctness switches OFF (debug only)
#   -NoMonitor           do not write logs\memory-*.csv while playing
#   -RayTracing          enable the structure builder (upstream calls it
#                        broken; see the warning it prints)
#   -FastBoot            skip logos and menus (testing only)
#
# ---------------------------------------------------------------------------
# Why this profile exists
# ---------------------------------------------------------------------------
# From a run on the reference machine (Ryzen 7 5700G, RX 6900 XT, 32 GB):
#
#   process memory: 26634 MB private, 40750 MB committed
#   the title's page pool (mapped, 1 GB and more) 3977 MB (0 MB in memory)
#   the PC has 4645 MB free ... 2653 MB left to commit
#   compile memory floors: physical_mb=1024 commit_mb=4096
#   1402 host pipelines failed (608 compute; 443 graphics; 351 mesh) 0x8007000e
#   draws dropped for pipelines not made yet frame=2351 draws=478 pipelines=248
#
# Those 1402 failures are NOT a VRAM problem. `scarlett_gpu::compilemem` starts
# a driver compile only while free *commit* (RAM + page file) stays above
# SCARLETT_COMMIT_FLOOR_MB (4096). Free commit fell to 2653 MB, so every compile
# was refused, every pipeline came back 0x8007000E, and every draw that needed
# one was dropped. That is why the picture stayed black and why text was
# missing - not a rendering fault.
#
# Three levers, in order of effect:
#   1. Raise the commit limit          -> configure-pagefile.ps1, then reboot
#   2. Take the page pool out of it    -> SCARLETT_FILE_BACKED_PAGES=1
#   3. Stop over-committing host RAM   -> a SCARLETT_TEXTURE_SOFT_MB that fires
#
# Settings corrected relative to the profile this started from:
#   * Seven VICTORY_* variables did nothing: the engine reads SCARLETT_* only.
#   * SCARLETT_TEXTURE_SOFT_MB caps *host RAM* copies of textures, not VRAM. At
#     12288 it never triggered. The card budget is SCARLETT_VRAM_BUDGET_MB,
#     which nothing set, so nothing capped the card.
#   * SCARLETT_PIPELINE_WAIT_MS defaults to 500, not 0. Setting 8 cut the
#     per-frame wait budget by 62x and dropped draws directly.
#   * SCARLETT_SHADER_LOOP_LIMIT is a `diagnostics` switch defaulting to 2^20.
#     Forcing a low value truncates every translated loop. Never set here.
#   * SCARLETT_SAMPLED_EVICT and SCARLETT_LEVELS_ON_DEMAND were forced on;
#     upstream's tuned table sets both to 0 after foliage flicker.
#   * `scarlett run` does not apply the image settings `scarlett play` does.
#     The ones that affect what you see are set below.

param(
    [switch]$SkipShaders,
    [switch]$SkipWarm,
    [switch]$NoPreread,
    [ValidateRange(0.25, 16)][double]$PrereadGb = 6,
    # Run as a Series S instead of a Series X. The title picks its
    # resolution and its memory budgets by the console it is told it is on,
    # so this is not a cosmetic setting: as a Series S it is given 7,776 MiB
    # in one range instead of 10 GiB GPU-optimal plus 3.5 GiB standard, and
    # it streams harder to stay inside that. A Series X needs about 6 GB more
    # commit; check the launcher's memory page before using the default on a
    # machine with a small pagefile.
    [switch]$SeriesS,
    # Accepted and ignored: a Series X is the default since 0.3.11. Kept so
    # old command lines and shortcuts still run.
    [switch]$SeriesX,
    [switch]$RayTracing,
    [switch]$FastBoot,
    [switch]$NoLook,
    [switch]$NoFileBacked,
    # Show a new texture without waiting for its upload to finish. Off: the
    # neutral grey stands in for it meanwhile, a frame or less on average. On,
    # that grey goes, and the card may read memory that is not there yet.
    [switch]$ShowAtOnce,
    [switch]$NoMonitor,
    [switch]$Preload,
    [switch]$NoLaunch,
    [switch]$Measure,
    [switch]$FillTitle,
    [int]$ThinThreads = 0,
    # The folder holding the title executable. Nothing about any title is kept
    # in this repository: supply your own copy. Resolution order: this switch,
    # then SCARLETT_GAME_DIR, then game_dir in the runtime's scarlett.toml,
    # then a folder beside the runtime that holds the executable.
    [string]$GameDir,
    # The ScarlettPort checkout, the one holding engine\target\release.
    # Resolution order: this switch, then SCARLETT_DIR, then the parent of this
    # script's folder, then a sibling named ScarlettPort.
    [string]$ScarlettDir,
    [string]$CacheDir = 'C:\scarlett-cache',
    # Minimum working set kept in RAM for the title, in GB. -1 picks half of
    # installed RAM; 0 turns it off. See the block near the launch.
    [int]$KeepRamGb = -1,
    # The most RAM the game may occupy, in GB; 0 sets no limit. Windows holds
    # it: what does not fit goes to the page file, so the PC stays usable, and
    # the game waits for the disk when it needs more than this at once. It
    # lowers what sits in RAM, not what the game commits.
    # wave64 X from 0.2.0 holds it itself as well (VICTORY_MAX_RAM_GB), and
    # sends out first the title's pages under textures the card has.
    [ValidateScript({ if ($_ -eq 0 -or $_ -ge 4) { $true } else { throw 'MaxRamGb is 0 (no limit) or at least 4.' } })]
    [int]$MaxRamGb = 0,
    # How long a frame may wait for a pipeline that is not built yet, in ms.
    # -1 picks from whether a preload has been run. This is the freeze/pop
    # trade-off: higher means freezes, lower means objects appear late.
    [int]$PipelineWaitMs = -1,
    # Save PNGs of presented frames into profile\logs\captures, so the picture
    # can be looked at rather than described. Needs a runtime built with
    # --features diagnostics.
    [switch]$Capture,
    # <from>,<to>[,<every>] seconds after the world's first heavy frame.
    # <from>,<to>,<every>. from and to are seconds after the world starts;
    # **every is a frame count, not seconds**. The engine's rule is
    # `(from..=to).contains(&seconds) && n.is_multiple_of(every)`, where n is
    # the frame number, so `0,600,5` means every fifth frame -- about two PNGs
    # a second at these frame rates, not one every five seconds. A run here
    # wrote 836 images that way and cost real frame time while playing, which
    # made its own frame-rate figures worthless. The default is one frame in
    # 600: roughly one a minute at 10 fps.
    [string]$CaptureWindow = '0,900,600',
    # Empty texture blocks kept ready, 64 MiB each, clamped to 64 by the
    # engine. 0 picks from whether a preload has been run.
    [int]$SpareBlocks = 0,
    # Fetch the D3D12 Agility SDK from Microsoft's NuGet package if it is missing.
    [switch]$GetD3D12,
    # Leave a submitted host list without one until the title resets it. A
    # memory candidate, off in the engine and unmeasured here.
    [switch]$ListLazy,

    # Cut what the layer keeps in host RAM, at the cost of making some of it
    # again. Measured on the reference machine while playing (run
    # 20261202-234207), the process held 29,402 MB private of a 51,348 MB
    # commitment, with 18,843 MB of it resident and 1,006 MB of physical RAM
    # free. Where it sat:
    #
    #   at console addresses (the title's own)  4,830 MB private
    #                                          10,950 MB mapped (file-backed)
    #   at host addresses                      24,388 MB private
    #                                          11,178 MB mapped
    #
    # So the title's own 13.5 GiB console budget is not the problem: the host
    # side is, at 24 GB. Of that, the named buckets account for about 5 GB
    # (host copies of title memory 4,207 blocks / 4,639 MB; shader containers
    # 188 MB; translated shaders 120 MB). The rest is spread over 104,908
    # regions, which is the layer's heap and the driver's command memory, and
    # it grows with the number of host command lists: 2,459 of them at that
    # point, climbing by about nine a second.
    #
    # Two things follow, and this switch does both:
    #
    #   1. SCARLETT_TEXTURE_SOFT_MB was 5,436 (a sixth of 32 GB) while the
    #      copies sat at 4,639 MB, so the sweep never fired -- the log's own
    #      "0 unmapped texture copies let go under host pressure (0 MB)".
    #      A cap under what is actually held makes it let go of the copies
    #      idle for seconds. It never refuses a new copy, so it cannot leave
    #      a surface untextured the way SCARLETT_TEXTURE_BUDGET_MB can.
    #   2. SCARLETT_ALLOCATOR_TRIM_S is 30 s. At nine lists a second, a
    #      shorter age returns the driver's command memory sooner.
    #
    # Untested for its effect on frame time: letting a copy go means making
    # it again later, which is host work. Measure both with -Measure before
    # keeping it.
    [switch]$LeanMemory,

    # Override the card budget the profile works out from the card's own size.
    # This exists to test one hypothesis, and it is worth stating because it
    # may be the largest single thing wrong with memory here.
    #
    # WDDM charges a process's video-memory allocations to its commit, so the
    # card's memory counts against RAM plus the page file. XCL's notes describe
    # hitting exactly this and give figures for it. The arithmetic here fits:
    # with the world loaded the texture queue sat at 13,414-13,424 MB in use
    # against a 13,145 MB line, while host-address private memory was 24,388 MB
    # of which the named buckets (host copies 4,639 MB, shader containers
    # 188 MB, translated shaders 120 MB) account for about 5 GB. The ~19 GB
    # left over is close to the card's 13.4 GB plus a few GB of the layer's
    # heap and the driver's command memory.
    #
    # If that is right, lowering this frees host commit roughly one for one,
    # and costs texture residency on the card instead. UNTESTED: the number to
    # watch is "host addresses ... private" in the process memory line, which
    # should fall by about as much as the budget does.
    [int]$CardBudgetMb = 0,

    # How long a block the title has just opened by a write is left open, in
    # microseconds. The engine does this already, at 3,000, and the profile did
    # not touch it.
    #
    # The engine's own figures: 220 of a frame's 586 faults came within 3 ms of
    # a refresh taking the block and making it read-only, while the title was
    # still writing it, and the next refresh asks again within a millisecond --
    # read-only, written, opened, up to a dozen times a frame. -GuardHot 50 did
    # nothing here because it left only 5% of blocks open. (An earlier note in
    # this file put page guards at 38.9 ms a frame and called them the largest
    # single cost: that is a ScarlettPort figure. On foxhound, asking the write
    # watch and the guards is 0.5 ms median over 105 samples.)
    #
    # The cost is the same trade as -GuardHot: a resting block counts as
    # written at every asking, so it is copied at each refresh that takes it.
    # Nothing is missed either way.
    #
    # foxhound's default is 3,000 us. It shipped 500 in 0.8.3, measured on one
    # PC -- "frame median 1.0 ms less (31 of 41 neighbouring 20 s windows;
    # RTX 4070, Ryzen 5 5600X, Series S)" and ~10 MB a frame fewer copies --
    # then went back to 3,000 "until it is measured on more". So 500 is a
    # measured improvement looking for a second machine, which is what
    # -GuardRestAb is for.
    [int]$GuardRestUs = 0,

    # VICTORY_GUARD_REST_AB=<a>:<b>, microseconds, a and b by turns every 20
    # seconds, each switch written to the log. Earlier runs here sent '1' and
    # then 'ab'; both fail the engine's split on ':' and wrote nothing, which
    # is why two A/B attempts came back empty. The format is from the source
    # (victory-gpu/src/watch.rs), not guessed. 500:3000 compares upstream's
    # measured value against its current default in one run.
    [string]$GuardRestAb = '',

    # Arguments for the title itself, after the engine's own. Every layer in
    # this family takes them the same way: `apps/victory/src/main.rs` declares
    # `#[arg(last = true)] title_args` and hands them to the title through
    # `set_title_args`, so they arrive at the title's command line. larp's own
    # bin/launch.ps1 passes `-skipToIIS` by default, which is the title's
    # argument to go straight in rather than sit at the intro -- that is how a
    # measurement run reaches the world with nobody at the controls.
    [string[]]$TitleArgs = @(),

    # -TitleArgs -skipToIIS, which is what larp sends unless asked for the
    # intro. Kept as its own switch because it is the one that makes a
    # measured run possible: at a menu the guards cost 0.00 ms and 13 draws a
    # frame, so there is nothing to measure.
    [switch]$SkipIntro,

    # Keep the card's clocks up between submissions with a never-ending
    # compute job (CARD_AWAKE). Costs power and heat all the time.
    [switch]$CardAwake,

    # The relay's stage. 2 is the engine's own default and what this profile
    # has always sent: a submission that reads title memory a flight's shaders
    # may write waits only for the flights that declared that memory, not for
    # everything in the air. 1 makes every such submission wait for
    # everything -- slower, and the conservative setting if a run is losing
    # the device. 0 turns the relay off.
    #
    # Here for one reason: with the world loaded, two runs out of two ended
    # with "host GPU device removed after 6 submissions sent ahead (effective
    # relay mode 2)". That names the relay, so the relay is what to vary. It
    # does not show the relay is at fault.
    [ValidateSet('', '0', '1', '2')]
    [string]$Relay = '',
    [switch]$AmbientShape,

    # Flicker. foxhound names this one itself: a title that moves a texture
    # in its streaming memory unmaps it before mapping it again, and what was
    # on screen went black in between -- its own session play-1125-0127:
    # "faces, books, posters and sleeves for 0.3 to 2 s". It waits
    # TEXTURE_AWAY_MS (3000 by default) before giving the slot up, which
    # already covers that window; raise it for a title that stalls longer.
    # 0 gives the slot up at once, which is the blinking this repository set
    # out to avoid, so 0 is refused here.
    [int]$TextureAwayMs = 0,

    # Where host copies of textures start being let go. Under the line less
    # 2 percent of the budget nothing goes for 10 minutes; from the line to
    # 5 percent over it, anything idle 5 s goes; above that, 1.5 s. Evicted
    # textures are uploaded again when they are looked at, which is the other
    # half of the flicker: foxhound counted 24,700 of them (12 GB) made and
    # uploaded again in one session, and 13,000 in another. Unset, the line
    # is the budget less the larger of 768 MB and a twentieth of it, floored
    # at 90 percent -- 95 percent of a 16 GB card. Setting this replaces
    # that with a flat percentage, clamped by foxhound to 50-97.
    [int]$TextureRoomPercent = 0,
    [switch]$WarmAll,
    [int]$StreamBudgetMb = 0,
    [switch]$PipelineHoldDrawn,

    # The engine names its switches after its own layer: scarlett.exe reads
    # SCARLETT_*, victory.exe VICTORY_*, larp.exe LARP_*, longroad.exe
    # LONGROAD_*. A fork that renamed the exe but kept the old switch names
    # would be read wrong, so this forces the prefix: -EnvPrefix VICTORY.
    [string]$EnvPrefix = '',

    # foxhound only. One-sided windows become reserved buffers whose 64 KiB
    # pages get memory only as they are filled; a page never written holds
    # none. The candidate fix for the host-side memory MEASUREMENTS.md cannot
    # account for. Off, and untested on either runtime.
    [switch]$TiledWindows,

    # foxhound only, with -TiledWindows: MB of tiles in one heap of the pool
    # (64 by default there, held to 4..64). Smaller heaps are given back
    # sooner when windows go, at the cost of more of them.
    [int]$TileHeapMb = 0,
    # Read a texture's memory for a refresh without the mapping lock. The
    # engine's fast path is epoch-guarded: it reads the change counter before
    # and after, bails out if it moved or if the read failed, leaves streamed
    # mip selection on the locked path, and falls back to that path on any
    # failure. It targets the refreshes, which a frame line here put at 22.1 ms
    # of a 78.8 ms submitting thread. Off in the engine and unmeasured here, so
    # off unless you ask: run it against a run without it before believing it.
    [switch]$Lockless,
    # Turn off the per-frame re-read of a partly mapped texture, going back to
    # the engine's every-30th-frame default. Only worth it if you would rather
    # have the frame time than a correct close-up.
    [switch]$NoPartialWritten,
    # Sift out the refreshes known to copy nothing before the write watch is
    # asked ahead. Off, as upstream has it, and measured here to do nothing --
    # see the block that reads this for the figures. Kept as a switch so the
    # measurement can be repeated on other hardware rather than taken on trust.
    [switch]$FrontSift,
    # Detile title textures on the PC instead of on the card. The engine's
    # own note is that the card path moves only the address arithmetic of
    # the layout, that a unit test compares it with the PC path byte for
    # byte, and that it handles linear and every mode without pipe or bank
    # XOR. A run here saw only LINEAR, 4KB_S and 64KB_D, all of which it
    # handles. Use this if a texture ever comes out wrong.
    [switch]$NoGpuDetile,
    # Leave a block the title writes again and again open for this many
    # milliseconds instead of making it read-only after every refresh. Off
    # unless given. The engine says 50 is the value it A/Bs with.
    #
    # Why it might help: a run here spent 19.8 ms a frame waiting for the
    # guards and 15.9 ms changing protections, 35.7 ms of a 41.2 ms frame,
    # with 334 blocks made read-only each frame -- inside the 321-1,017 the
    # engine reports, where it also says nearly every such block is written
    # again and faults.
    #
    # Why it is not on by default: a resting block counts as written at every
    # asking, so it is copied at each refresh that takes it. That is the
    # opposite trade from -FrontSift, which sifts out refreshes
    # known to copy nothing. The two pull against each other, and which wins
    # here is a measurement, not a guess. Nothing is missed either way: the
    # engine states a resting block is read-only again at the first asking
    # after its rest.
    [int]$GuardHot = 0,
    # Write a streaming log beside the run's other logs: one line per
    # DirectStorage request with the file, the offset, the bytes and the times
    # it was enqueued, submitted, started and finished. Off unless given, and
    # it writes a lot.
    #
    # What it answers that nothing else here does: which folders the title
    # actually reads *during play* rather than merely opens at startup (a run
    # opened all 81 of its files in the first 42 seconds and kept them open for
    # twelve minutes, so the opens say nothing), and what a request's latency
    # really is, which is the direct measure of whether the source keeps up.
    [switch]$StreamLog,
    # Force the low-RAM profile on, or off. It is chosen automatically below
    # 24 GB of installed RAM, which catches a 16 GB machine. See the block that
    # sets it for what it changes and the figures behind each change.
    [switch]$LowRam,
    [switch]$NoLowRam,

    # -- Upscaling and frame generation -------------------------------------
    # None of the five below has been run here: this machine is AMD and the
    # repository holds no title profile carrying the upscaler route, which the
    # engine requires before any of them does anything. They exist so that a
    # player who has both can drive them from the profile instead of hand-
    # setting the variables, and so the launcher can say which of the
    # requirements is missing rather than starting and looking the same.
    #
    # The names are read out of the engine, not guessed: STREAMLINE_DIR,
    # DLSS_MODE and DLSS_PRESET are the three its own `upscaler-check` names,
    # and FRAMEGEN, FRAMEGEN_FRAMES, FSR_UPSCALE, FSR_FRAMEGEN and
    # FIDELITYFX_DIR are in its settings table. The bare DLSS enable exists
    # too and is deliberately left alone: which values it takes was not
    # established, and the mode is what `play --dlss <mode>` passes.
    #
    # The scene is rendered at the mode's scale and upscaled to the output, so
    # this changes what is drawn, not only how it looks.
    [ValidateSet('', 'off', 'dlaa', 'quality', 'balanced', 'performance')]
    [string]$Dlss = '',
    # The DLSS preset letter, passed through as given.
    [string]$DlssPreset = '',
    # The folder holding NVIDIA Streamline's DLLs. Without it the engine says
    # "no Streamline folder was given" and leaves DLSS and frame generation
    # off. Nothing is downloaded here: supply your own.
    [string]$StreamlineDir = '',
    # The folder holding AMD's FidelityFX DLLs, for FSR upscaling and FSR
    # frame generation (amd_fidelityfx_upscaler_dx12.dll and its loader).
    [string]$FidelityFxDir = '',
    # Frames shown for each one rendered: 2 to 6, the engine's own range. 0
    # leaves frame generation off. On NVIDIA this is DLSS Frame Generation,
    # which the engine runs through Streamline; on AMD it is FSR 3 frame
    # generation, which needs an upscaler of its own (-FsrUpscale, or DLSS).
    # Frame generation also wants card memory the texture queue would
    # otherwise take, so the card budget below is lowered while it is on.
    [ValidateRange(0, 6)][int]$FrameGen = 0,
    # AMD's PC upscaler in place of the title's own. The engine takes this as
    # an upscaler for frame generation as well, which is why FSR 3 frame
    # generation is NOT NVIDIA-only the way this repository used to say.
    [switch]$FsrUpscale,
    # Run the engine's own `upscaler-check` and stop: what Streamline, DLSS and
    # DLSS Frame Generation this PC has, without the title and without this
    # profile's settings. The one thing here a GeForce owner can run today.
    [switch]$CheckUpscaler
)
$ErrorActionPreference = 'Stop'

$Here    = Split-Path $MyInvocation.MyCommand.Path -Parent
# The console the title is told it is on. A Series X unless asked otherwise:
# the dump is the Series master build, and as a Series S the title is given
# 7,776 MiB against a Series X's 13.5 GiB and streams harder to fit, which
# costs exactly what is complained about -- scenery arriving late. A run here
# had 25.1 GB committed as a Series S against a commit limit of 81.8 GB, so
# the extra has room. `-SeriesS` goes back.
if ($SeriesX -and $SeriesS) { throw 'Pass one of -SeriesX and -SeriesS, not both.' }
if ($LowRam -and $NoLowRam) { throw 'Pass one of -LowRam and -NoLowRam, not both.' }

# How much RAM this machine has, needed here rather than further down where the
# rest of the memory sizing happens: the console the title is told it is on has
# to be decided before anything else, and on a small machine it is the first
# thing that has to give.
$installedRamMB = [int]((Get-CimInstance Win32_OperatingSystem).TotalVisibleMemorySize / 1024)

# The low-RAM profile. A measured run here, as a Series X on a 32 GB machine,
# left 360 MB of 32,616 MB free with the process holding 20,915 MB resident and
# 28,990 MB private: 23,745 MB of that is the layer's own heap at host
# addresses, 4,692 MB host copies of the title's memory in 4,105 copies. None of
# that fits in 16 GB, so a 16 GB machine needs different answers, not the same
# ones turned down a little.
#
# Auto below 24 GB, which catches a 16 GB machine without catching a 32 GB one.
# `-LowRam` forces it on, `-NoLowRam` off.
$lowRam = if ($NoLowRam) { $false } elseif ($LowRam) { $true } else { $installedRamMB -lt 24576 }

# The console. A Series X unless asked otherwise, because the dump is the
# Series master build and a Series S is given 7,776 MiB against a Series X's
# 10 GiB GPU-optimal plus 3.5 GiB standard, so it streams harder to fit -- which
# costs exactly what is complained about, scenery arriving late. But a Series X
# asks for about 6 GB more, so on the low-RAM profile a Series S is the lesser
# evil: late scenery beats a machine that swaps. `-SeriesX` overrides even
# there, for anyone who would rather try it and see.
$Console = if ($SeriesS) { 'series-s' }
           elseif ($SeriesX) { 'series-x' }
           elseif ($lowRam) { 'series-s' }
           else { 'series-x' }
$Cache   = $CacheDir

# -- Locate a runtime -------------------------------------------------------
# This profile started as ScarlettPort-only and its tuning still is: the ~60
# SCARLETT_* values below mean nothing to any other runtime, and the patch in
# patches/ is a diff of ScarlettPort's own source.
#
# What is NOT runtime-specific is the part that took longest to find: the page
# file and the commit limit, the minimum working set, the memory sampling and
# the frame measurement. Those are Windows, not the engine. So the other
# runtimes are offered with that work and without the tuning, rather than not
# at all, and the script says which of the two you are getting.
#
# Only ScarlettPort has been run here. The other three are listed from their
# own documented command line and have not been tested.
$Runtimes = @(
    [pscustomobject]@{ Name = 'ScarlettPort'; Tuned = $true;  Form = 'exe'
                       Prefix = 'SCARLETT'
                       Paths = @('engine\target\release\scarlett.exe') }
    # VIctory takes `run <exe> --execute --console <model>`, the same shape as
    # ScarlettPort, read from its own clap definition rather than guessed. So
    # the 'exe' form drives it unchanged.
    #
    # foxhound is this engine too: its layer is victory.exe, its settings file
    # is victory.example.toml and its switches are VICTORY_*, so the same paths
    # and the same prefix find and drive it. ScarlettPort is a fork of the same
    # upstream, which is why most switch names match once the prefix is off.
    #
    # It IS tuned now. 75 of the 110 switches this profile sets exist in
    # foxhound under VICTORY_; the other 35 are ScarlettPort's own and are
    # reported rather than set into the void. foxhound-switches.txt is the
    # list the translation reads, with the command that regenerates it.
    #
    # This is also the honest answer to "support AnyXboxX": AnyXboxX itself is
    # gone (HTTP 451), its live continuation El1xr is a GUI launcher of its own
    # that wave64 cannot drive, but the engine both of them run is this one.
    [pscustomobject]@{ Name = 'VIctory / foxhound'; Tuned = $true; Form = 'exe'
                       Prefix = 'VICTORY'
                       Paths = @('target\release\victory.exe',
                                 'runtime\target\release\victory.exe',
                                 'third_party\victory\target\release\victory.exe',
                                 'bin\victory.exe',
                                 'victory.exe') }
    # larp is the same engine again, renamed a third time. Its workspace lists
    # larp-core, larp-pe, larp-loader, larp-hle, larp-gpu, larp-shader and
    # larp-formats -- the crate set of scarlett-* and victory-*, name for
    # name. Its binary is bin\larp.exe and it ships its own launcher.cmd.
    #
    # Why it is here: on portwatch-vi.xyz's community leaderboard (checked
    # 2026-12-08) the two builds ahead of everything else are larp forks, and
    # iceboerg00/larp-amd is the AMD one -- 88.5 %, 28.8 fps, and 12 GB of
    # video memory with 12 GB of RAM, against the 24 GB of host-side memory
    # MEASUREMENTS.md cannot account for here.
    #
    # The prefix is read, not deduced: bin\launch.ps1 in the amd-4.6.1
    # release sets 37 $env:LARP_* variables of its own. larp-switches.txt
    # holds the 188 names its source spells out, taken with the same command
    # as the foxhound list, so the translation names what larp does not have
    # instead of setting it into the void.
    #
    # Only 43 of those 188 are also in foxhound's 699. larp is therefore not
    # a recent rename of the same tree the way foxhound is: it carries its
    # own switches, several AMD-specific. The settings this profile computes
    # were measured on ScarlettPort and foxhound, never on larp, which is why
    # it stays untuned whatever the translation manages to deliver.
    [pscustomobject]@{ Name = 'larp'; Tuned = $false; Form = 'exe'
                       Prefix = 'LARP'
                       Paths = @('bin\larp.exe',
                                 'target\release\larp.exe',
                                 'runtime\target\release\larp.exe',
                                 'larp.exe') }
    # longroad is the same engine under a fourth name: longroad-core,
    # longroad-pe, longroad-loader, longroad-hle, longroad-gpu,
    # longroad-shader, longroad-formats, longroad-pipeline.
    [pscustomobject]@{ Name = 'longroad'; Tuned = $false; Form = 'exe'
                       Prefix = 'LONGROAD'
                       Paths = @('bin\longroad.exe',
                                 'target\release\longroad.exe',
                                 'longroad.exe') }
    [pscustomobject]@{ Name = 'XCL';          Tuned = $false; Form = 'dir'
                       Paths = @('target\release\xcl.exe', 'xcl.exe') }
    [pscustomobject]@{ Name = 'Five Star Recomp'; Tuned = $false; Form = 'dir'
                       # <AssemblyName>fivestar</AssemblyName> in FiveStar.Cli.csproj.
                       # The first path is where `dotnet build -c Release` really
                       # puts it: the repository sets the artifacts output layout,
                       # so nothing lands under src\...\bin\Release. Checked on a
                       # build here with SDK 10.0.404, not guessed. The bare name
                       # covers a release download, where the exe sits at the top.
                       Paths = @('artifacts\bin\FiveStar.Cli\release\fivestar.exe',
                                 'fivestar.exe',
                                 'publish\fivestar.exe') }
)
# TuxBox is deliberately absent. It is not a launcher: build.py produces DLLs
# that sit beside the game, which then runs under Windows or Proton directly,
# and its only executable is `xshader`, a shader compiler. An earlier version
# of this table claimed `target\release\tuxbox.exe`, which does not exist.

function Find-Runtime([string]$dir) {
    if (-not $dir) { return $null }
    foreach ($r in $Runtimes) {
        foreach ($rel in $r.Paths) {
            $exe = Join-Path $dir $rel
            if (Test-Path -LiteralPath $exe) {
                # Several projects ship a victory.exe. Their engines are not
                # the same, and measurements were once filed under the wrong
                # one because this said "VIctory / foxhound" for all.
                $name = $r.Name
                if ($r.Prefix -eq 'VICTORY') {
                    # engine.txt beside the exe is how our own build says what it is.
                    $tag = Join-Path (Split-Path $exe -Parent) 'engine.txt'
                    $name = if (Test-Path -LiteralPath $tag) { (Get-Content -LiteralPath $tag -TotalCount 1).Trim() }
                            elseif (Test-Path -LiteralPath (Join-Path $dir 'Foxhound.exe')) { 'foxhound (release)' }
                            elseif ($exe -match 'wave64x') { 'wave64 X' }
                            elseif ($exe -match 'AnyXboxX') { "AnyXboxX's VIctory" }
                            else { $name }
                    $name += ', built ' + (Get-Item -LiteralPath $exe).LastWriteTime.ToString('yyyy-MM-dd')
                }
                return [pscustomobject]@{ Name = $name; Exe = $exe; Dir = $dir
                                          Tuned = $r.Tuned; Form = $r.Form
                                          Prefix = $r.Prefix }
            }
        }
    }
    return $null
}

# A fork this table has never heard of.
#
# Every fork of this engine renames itself all the way through, and does it
# the same way each time. Checked on the builds the community leaderboard
# ranks (2026-12-08): iceboerg00/larp-amd and Androtim/MiniXS and
# VGLALALA/ReVictory-RDNA3 carry apps\larp and crates named larp-*;
# lobomfz/VIctory-xmem and ReTerryDavis/ReVIctory carry apps\victory;
# Lesloo/longroad carries apps\longroad and longroad-core, longroad-pe,
# longroad-loader, longroad-hle, longroad-gpu, longroad-shader,
# longroad-formats, longroad-pipeline. Two of them drop a marker file at the
# engine's root that names the family outright: .larp-root and .victory-root.
# ByBogdy/victory-bogdy keeps the whole engine one level down, in runtime\.
#
# So rather than chase each new fork into this table, read the name the fork
# gave itself and build the paths from it. The switches follow the same rule,
# which is where the prefix comes from. A fork found this way is never marked
# tuned: no switch list has been taken from it, so the translation warns and
# says what it sent.
function Find-ForkRuntime([string]$dir) {
    if (-not $dir -or -not (Test-Path $dir)) { return $null }
    foreach ($root in @($dir, (Join-Path $dir 'runtime'))) {
        if (-not (Test-Path $root)) { continue }
        $names = New-Object System.Collections.Generic.List[string]
        # .larp-root, .victory-root, .<whatever>-root
        Get-ChildItem -LiteralPath $root -Filter '.*-root' -Force -File -ErrorAction SilentlyContinue |
            ForEach-Object { $names.Add($_.Name.Substring(1, $_.Name.Length - 6)) }
        # apps\<name>, the workspace member that builds the layer
        $apps = Join-Path $root 'apps'
        if (Test-Path $apps) {
            Get-ChildItem -LiteralPath $apps -Directory -ErrorAction SilentlyContinue |
                ForEach-Object { $names.Add($_.Name) }
        }
        # <name>.example.toml, the settings file beside the layer
        Get-ChildItem -LiteralPath $root -Filter '*.example.toml' -File -ErrorAction SilentlyContinue |
            ForEach-Object { $names.Add(($_.Name -replace '\.example\.toml$', '')) }

        foreach ($n in ($names | Select-Object -Unique)) {
            if ($n -notmatch '^[A-Za-z][A-Za-z0-9_-]{1,23}$') { continue }
            foreach ($rel in @("bin\$n.exe", "target\release\$n.exe", "$n.exe")) {
                $exe = Join-Path $root $rel
                if (Test-Path -LiteralPath $exe) {
                    return [pscustomobject]@{
                        Name   = "$n (a fork this profile has not seen)"
                        Exe    = $exe; Dir = $dir; Tuned = $false; Form = 'exe'
                        Prefix = ($n -replace '-', '_').ToUpperInvariant() }
                }
            }
        }
    }
    return $null
}

# Last resort: a release zip, where nothing but the exe was shipped - no apps
# folder, no marker file, no example.toml. Of the 63 builds PortWatch ranks,
# most are forks of this one engine under a new repo name, and a fork keeps
# the layer's own exe name (victory.exe, larp.exe, longroad.exe), so the exe
# we find also gives the switch prefix. Only acted on when the folder holds
# exactly one candidate: two exes and we cannot tell which is the layer.
function Find-LooseRuntime([string]$dir) {
    if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { return $null }
    $skip = @('launch', 'launcher', 'setup', 'install', 'installer', 'unins000',
              'crashpad_handler', 'vc_redist', 'dxsetup', 'python', 'cargo', 'rustc')
    foreach ($root in @($dir, (Join-Path $dir 'runtime'))) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        $found = New-Object System.Collections.Generic.List[object]
        foreach ($rel in @('', 'bin', ('target' + [char]92 + 'release'))) {
            $d = if ($rel) { Join-Path $root $rel } else { $root }
            if (-not (Test-Path -LiteralPath $d)) { continue }
            Get-ChildItem -LiteralPath $d -Filter '*.exe' -File -ErrorAction SilentlyContinue |
                Where-Object { $skip -notcontains $_.BaseName.ToLowerInvariant() } |
                Where-Object { $_.BaseName -match '^[A-Za-z][A-Za-z0-9_-]{1,23}$' } |
                ForEach-Object { $found.Add($_) }
            if ($found.Count -gt 0) { break }
        }
        if ($found.Count -ne 1) { continue }
        $f = $found[0]
        return [pscustomobject]@{
            Name   = ('{0} (found by name alone - no marker file, no apps folder)' -f $f.BaseName)
            Exe    = $f.FullName; Dir = $dir; Tuned = $false; Form = 'exe'
            Prefix = ($f.BaseName -replace '-', '_').ToUpperInvariant() }
    }
    return $null
}

$rt = Find-Runtime $ScarlettDir
if (-not $rt) { $rt = Find-Runtime $env:SCARLETT_DIR }
if (-not $rt) { $rt = Find-ForkRuntime $ScarlettDir }
if (-not $rt) { $rt = Find-ForkRuntime $env:SCARLETT_DIR }
if (-not $rt) { $rt = Find-LooseRuntime $ScarlettDir }
if (-not $rt) { $rt = Find-LooseRuntime $env:SCARLETT_DIR }
if (-not $rt) {
    $up = Split-Path $Here -Parent
    $gp = Split-Path $up -Parent
    # wave64's own engine first: engine\ beside profile\.
    foreach ($c in @((Join-Path $up 'engine'), $up, (Join-Path $gp 'ScarlettPort'), (Join-Path $gp 'xcl'),
                     (Join-Path $gp 'five-star-recomp'), (Join-Path $gp 'five-star-recomp'))) {
        $rt = Find-Runtime $c
        if ($rt) { break }
    }
}
if (-not $rt) {
    throw ("No runtime found. Pass -ScarlettDir <folder>, or set SCARLETT_DIR. Looked for: " +
           (($Runtimes | ForEach-Object { $_.Paths[0] }) -join ', '))
}
Write-Host ""
Write-Host ("Runtime          {0}  ({1})" -f $rt.Name, $rt.Dir) -ForegroundColor Cyan
if (-not $rt.Tuned) {
    Write-Host "Tuning           none - the SCARLETT_* profile is ScarlettPort's." -ForegroundColor Yellow
    Write-Host "Applied anyway   page file, working set, memory sampling, measurement." -ForegroundColor Yellow
    Write-Host "                 Untested on this runtime." -ForegroundColor Yellow
}
$Root = $rt.Dir
$vic  = $rt.Exe

# ---------------------------------------------------------------------------
# What this runtime calls a switch, and whether it has it at all
# ---------------------------------------------------------------------------
# Loaded here, before anything is printed, because the panels below name
# switches on screen. Naming SCARLETT_TEXTURE_SOFT_MB while running foxhound,
# which has no such switch and will not be given it, is the kind of screen that
# makes a reader trust a number that was never applied.
$script:Prefix = if ($EnvPrefix) { ($EnvPrefix -replace '-', '_').ToUpperInvariant().TrimEnd('_') }
                 elseif ($rt.Prefix) { $rt.Prefix } else { 'SCARLETT' }
if ($EnvPrefix) { Write-Host ("Switch prefix    {0}_* (forced with -EnvPrefix)" -f $script:Prefix) -ForegroundColor Yellow }
$script:Known  = @{}
if ($script:Prefix -ne 'SCARLETT') {
    $manifest = Join-Path $Here ("{0}-switches.txt" -f $script:Prefix.ToLower())
    if (-not (Test-Path $manifest) -and $script:Prefix -eq 'VICTORY') {
        $manifest = Join-Path $Here 'foxhound-switches.txt'
    }
    if (Test-Path $manifest) {
        foreach ($line in Get-Content -LiteralPath $manifest) {
            $n = $line.Trim()
            if ($n -and -not $n.StartsWith('#')) { $script:Known[$n] = $true }
        }
    }
}

# The name to print for a switch: this runtime's own, or a plain statement that
# it does not have one.
function Switch-Label([string]$bare) {
    if ($script:Prefix -eq 'SCARLETT' -or $script:Known.Count -eq 0 -or $script:Known.ContainsKey($bare)) {
        return "{0}_{1}" -f $script:Prefix, $bare
    }
    return "not on $($rt.Name)"
}

# Set one of this runtime's own switches, under its own prefix, and only if
# its manifest lists it. Written after a larp run set VICTORY_BCPACK_TABLES
# on a runtime that has no such switch: the whole point of the manifest is
# that this profile does not set names into the void, and the blocks below
# were spelling VICTORY_ out by hand. Returns $true when it was set.
function Set-Switch([string]$bare, [string]$value) {
    if ($script:Known.Count -gt 0 -and -not $script:Known.ContainsKey($bare)) { return $false }
    Set-Item -LiteralPath ("Env:{0}_{1}" -f $script:Prefix, $bare) -Value $value
    return $true
}

# Does this runtime have that subcommand? The four engines share a crate set
# but not a command line: larp answers `shaders` with "unrecognized subcommand
# 'shaders'" and exit 2, which used to end the launch with a thrown error
# instead of simply skipping a step larp cannot do. Ask clap, once per name,
# the same way the `preread` probe below does.
$script:HasCmd = @{}
function Test-Subcommand([string]$name) {
    if ($script:HasCmd.ContainsKey($name)) { return $script:HasCmd[$name] }
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & $vic $name --help *> $null; $ok = ($LASTEXITCODE -eq 0) }
    catch { $ok = $false }
    $ErrorActionPreference = $prev
    $script:HasCmd[$name] = $ok
    return $ok
}

# -- What this PC can upscale with, asked of the engine ---------------------
# `upscaler-check` loads Streamline and reports what this GPU supports without
# the title and without any of the settings below. It is the honest answer to
# "does my GeForce do DLSS here": the engine's, not this profile's.
if ($CheckUpscaler) {
    if (-not (Test-Subcommand 'upscaler-check')) {
        Write-Warning ("{0} has no 'upscaler-check' command." -f $rt.Name)
        exit 1
    }
    # Through Set-Switch, so the names carry this runtime's prefix: the check
    # runs before the translation pass at the end of the script.
    if ($StreamlineDir) { [void](Set-Switch 'STREAMLINE_DIR' $StreamlineDir) }
    if ($Dlss -and $Dlss -ne 'off') { [void](Set-Switch 'DLSS_MODE' $Dlss) }
    if ($DlssPreset) { [void](Set-Switch 'DLSS_PRESET' $DlssPreset) }
    # Start-Process, not `& $vic`: the engine logs to stderr and PowerShell 5.1
    # wraps each stderr line of a native executable in a NativeCommandError, so
    # the report would arrive buried in red. Checked on a run here.
    Write-Host ("Asking {0} what this PC can upscale with..." -f $rt.Name) -ForegroundColor Cyan
    $p = Start-Process -FilePath $vic -ArgumentList 'upscaler-check', '--device' -NoNewWindow -Wait -PassThru
    exit $p.ExitCode
}

# -- Locate your own copy ---------------------------------------------------
$TitleExe = 'game_scarlett_master.exe'
$Game = $GameDir
if (-not $Game) { $Game = $env:SCARLETT_GAME_DIR }
if (-not $Game) {
    # The folder picked in the launcher's window, so both use the same copy.
    $saved = (Get-ItemProperty 'HKCU:\Software\wave64' -ErrorAction SilentlyContinue).GameDir
    if ($saved -and (Test-Path -LiteralPath (Join-Path $saved $TitleExe))) { $Game = $saved }
}
if (-not $Game) {
    # ScarlettPort keeps its settings at engine\scarlett.toml; foxhound and
    # VIctory keep theirs beside the layer as victory.toml. Look for whichever
    # this runtime has rather than assuming the fork this profile grew up with.
    $toml = Join-Path $Root 'engine\scarlett.toml'
    if (-not (Test-Path $toml)) {
        foreach ($cand in @((Join-Path $Root 'victory.toml'),
                            (Join-Path (Split-Path $rt.Exe -Parent) 'victory.toml'),
                            (Join-Path $Root 'scarlett.toml'))) {
            if (Test-Path $cand) { $toml = $cand; break }
        }
    }
    if (Test-Path $toml) {
        $m = Select-String -Path $toml -Pattern "^\s*game_dir\s*=\s*['`"](.+)['`"]" | Select-Object -First 1
        if ($m) { $Game = $m.Matches[0].Groups[1].Value }
    }
}
if (-not $Game) {
    $Game = Get-ChildItem (Split-Path $Root -Parent) -Directory -ErrorAction SilentlyContinue |
            Where-Object { Test-Path (Join-Path $_.FullName $TitleExe) } |
            Select-Object -First 1 -ExpandProperty FullName
}
if (-not $Game) {
    throw ("No copy found. Pass -GameDir <folder holding {0}>, set {1}_GAME_DIR, or put game_dir in the runtime's settings file." -f $TitleExe, $script:Prefix)
}
if (-not (Test-Path (Join-Path $Game $TitleExe))) { throw "$TitleExe not found in $Game" }

# -- D3D12 Agility SDK ------------------------------------------------------
# ScarlettPort's own requirement, and only its own: checking it for every
# runtime was wrong and stopped XCL before it started.
#
# The two DLLs are Microsoft's, fetched from their NuGet package rather than
# kept in this repository. Upstream's BUILDING.md says plainly "do not commit
# these DLLs", and a repository whose protection is that it holds no binaries
# should not start holding one. -GetD3D12 does the fetch.
function Install-AgilitySdk([string]$into, [string]$version = '1.614.1') {
    $tmp = Join-Path $env:TEMP ("agility-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $tmp | Out-Null
    try {
        $pkg = Join-Path $tmp 'agility.zip'
        $url = "https://www.nuget.org/api/v2/package/Microsoft.Direct3D.D3D12/$version"
        Write-Host "Fetching the D3D12 Agility SDK $version from nuget.org..." -ForegroundColor Cyan
        Invoke-WebRequest -Uri $url -OutFile $pkg -UseBasicParsing
        Expand-Archive -Path $pkg -DestinationPath $tmp -Force
        New-Item -ItemType Directory -Force $into | Out-Null
        $from = Join-Path $tmp 'build\native\bin\x64'
        foreach ($f in 'D3D12Core.dll', 'd3d12SDKLayers.dll') {
            $src = Join-Path $from $f
            if (-not (Test-Path $src)) { throw "$f is not in the package" }
            Copy-Item $src (Join-Path $into $f) -Force
        }
        Write-Host ("Placed D3D12Core.dll and d3d12SDKLayers.dll in {0}" -f $into) -ForegroundColor Green
    }
    finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

if ($rt.Tuned) {
    # The Agility runtime sits beside the layer, whatever the layer is called.
    # Deriving it from the exe we actually found, rather than from
    # ScarlettPort's engine\target\release, is what makes this work on
    # foxhound, whose victory.exe sits at target\release or at the top of a
    # release zip. Keep the old path as the fallback so nothing moves for
    # ScarlettPort when the exe is somewhere unusual.
    $d3dDir  = Join-Path (Split-Path $rt.Exe -Parent) 'D3D12'
    if (-not (Test-Path (Join-Path $d3dDir 'D3D12Core.dll'))) {
        $legacy = Join-Path $Root 'engine\target\release\D3D12'
        if (Test-Path (Join-Path $legacy 'D3D12Core.dll')) { $d3dDir = $legacy }
    }
    $agility = Join-Path $d3dDir 'D3D12Core.dll'
    if ((-not (Test-Path $agility)) -and $GetD3D12) { Install-AgilitySdk $d3dDir }
    if (-not (Test-Path $agility)) {
        if ($script:Prefix -eq 'SCARLETT') {
            # ScarlettPort needs the Agility runtime put there by us or by its
            # own get-d3d12, and will not start without it. Refuse plainly.
            throw ("D3D12Core.dll is missing from $d3dDir.`n" +
                   "Run this script once with -GetD3D12 to fetch it from Microsoft's NuGet package, " +
                   "or use ScarlettPort's own: scarlett get-d3d12")
        }
        # Another runtime, a release download most likely. foxhound ships as a
        # zip whose launcher fetches the newer Direct3D 12 runtime itself when
        # Windows needs it, so a missing D3D12 folder here is not our business
        # to refuse over: say it and let the runtime decide.
        Write-Host "Direct3D 12      left to $($rt.Name) (no D3D12 folder beside its exe)" -ForegroundColor DarkYellow
        $d3dDir = $null
    }
}

# ===========================================================================
# Preflight: the commit budget decides everything
# ===========================================================================
# A compile is refused as soon as (free commit - its estimated size) falls under
# SCARLETT_COMMIT_FLOOR_MB. So measure the machine's real limit and size the
# caches from it, instead of using fixed numbers.

$os          = Get-CimInstance Win32_OperatingSystem
$commitLimit = [int]($os.TotalVirtualMemorySize / 1024)   # MB: RAM + page file
$ramMB       = [int]($os.TotalVisibleMemorySize / 1024)
$pageMB      = $commitLimit - $ramMB
$cacheDrive  = (Split-Path $Cache -Qualifier)
$cFree       = [int]((Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$cacheDrive'").FreeSpace / 1MB)

Write-Host ""
Write-Host "=== Memory budget ===" -ForegroundColor Green
Write-Host ("RAM              {0,8} MB" -f $ramMB)
Write-Host ("Page file        {0,8} MB" -f $pageMB)
Write-Host ("Commit limit     {0,8} MB" -f $commitLimit)
Write-Host ("Free on $cacheDrive       {0,8} MB" -f $cFree)

# The layer committed 40750 MB at peak on the reference machine, and the compile
# floor wants 4096 MB kept free on top of that, permanently.
$needed = 40750 + 4096
if ($commitLimit -lt $needed) {
    Write-Host ""
    Write-Warning ("Commit limit too low: {0} MB for a {1} MB peak." -f $commitLimit, $needed)
    Write-Warning "This is what refuses pipeline compiles and leaves the picture black."
    Write-Warning "Fix it once, as Administrator, then reboot:"
    Write-Host   ("    powershell -ExecutionPolicy Bypass -File `"{0}`"" -f (Join-Path $Here 'configure-pagefile.ps1')) -ForegroundColor Cyan
    Write-Host ""
}

# Cap on host-RAM copies of textures, sized from the real commit limit. The
# reference run held 4051 MB of them under a 12288 cap that therefore never
# fired.
$byCommit =
    if     ($commitLimit -ge 73728) { 8192 }   # >= 72 GB: a large fixed page file is in place
    elseif ($commitLimit -ge 57344) { 6144 }   # >= 56 GB
    elseif ($commitLimit -ge 45056) { 4096 }   # >= 44 GB
    else                            { 2560 }   # default page file: keep it tight

# ...but the binding constraint is physical RAM, not the commit limit, and
# sizing on commit alone was wrong. Measured on the reference machine with a
# 81,768 MB commit limit, which picked 8192 here: free commit never fell below
# 35,000 MB, while free *physical* RAM fell to 451 MB with the process at
# 22,790 MB private. That is under SCARLETT_MEMORY_FLOOR_MB (1,024), so the
# guard throttled a compile — one refusal, where the commit wall used to cause
# 1,402. The commit fix held; the RAM ceiling is a different ceiling.
#
# A sixth of installed RAM leaves room for the rest of the process, the page
# pool's working set and the system. On 32 GB that is about 5.3 GB rather than
# the 8 GB the commit tier alone would allow.
$byRam = [int]($ramMB / 6)
$textureSoftMB = [Math]::Max(1536, [Math]::Min($byCommit, $byRam))
# -LeanMemory: two thirds of that, so the sweep fires at all. The measured run
# held 4,639 MB of copies under a 5,436 cap and let go of nothing.
if ($LeanMemory) { $textureSoftMB = [Math]::Max(1536, [int]($textureSoftMB * 2 / 3)) }

# Card budget, derived from the card rather than hardcoded. The reference run
# held 13343 MB of a 14999 MB budget on a 16 GB card and the driver had nothing
# left to build a pipeline with, so keep a reserve for the driver's own
# allocations and for pipeline creation.
#
# Win32_VideoController.AdapterRAM is a signed 32-bit field and saturates at
# 4095 MB, so a 16 GB card reads as 4 GB through it. The real figure is
# qwMemorySize under the display-class key. Enumerating that key denies access
# on the \Properties subkey, hence -ErrorAction SilentlyContinue, never Stop.
function Get-CardMemoryMB {
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}'
    $best = 0
    Get-ChildItem $key -ErrorAction SilentlyContinue | ForEach-Object {
        $qw = (Get-ItemProperty $_.PSPath -Name 'HardwareInformation.qwMemorySize' -ErrorAction SilentlyContinue).'HardwareInformation.qwMemorySize'
        if ($qw) { $mb = [int]([uint64]$qw / 1MB); if ($mb -gt $best) { $best = $mb } }
    }
    if ($best -le 0) {
        $ram = (Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
                Where-Object { $_.AdapterRAM } |
                Measure-Object -Property AdapterRAM -Maximum).Maximum
        if ($ram) { $best = [int]($ram / 1MB) }
    }
    return $best
}

# How much of the library a preload has already filled. Several settings below
# depend on it, so it is read once here rather than in each of them.
$warmed = 0
$warmDone = Join-Path $CacheDir 'pipelines\warm-done.txt'
if (Test-Path $warmDone) { $warmed = (Get-Content $warmDone -ReadCount 0).Count }

# Which card this is. Nothing below is gated on it; this exists to say what
# has been tested and what has not, rather than to imply support.
function Get-CardVendor {
    try {
        $ids = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
               Where-Object { $_.PNPDeviceID } | ForEach-Object { $_.PNPDeviceID }
        if ($ids -match 'VEN_1002') { return 'AMD' }
        if ($ids -match 'VEN_10DE') { return 'NVIDIA' }
        if ($ids -match 'VEN_8086') { return 'Intel' }
    } catch { }
    return 'unknown'
}
$vendor = Get-CardVendor

$cardMB = Get-CardMemoryMB
# Take 70 percent of the card. Two reasons for a fraction rather than a fixed
# reserve: it scales from a 12 GB card to a 24 GB one, and the figure that
# matters is how much the driver still has for pipeline creation, which grows
# with the card.
#
# On the reference 16368 MB card the system offers this process a 14999 MB
# budget, and the failing run sat at 13343 MB of it. 70 percent gives 11457 MB,
# leaving about 3.5 GB of the system budget for the driver. With -RayTracing the
# structure builder needs more of the card, so allow 80 percent and accept the
# tighter margin.
if ($cardMB -gt 0) {
    # 70 percent while the driver still has to build pipelines in play, which
    # needs card memory of its own. Once a preload has filled the library it
    # builds far fewer, so the texture queue can have more: measured here, the
    # queue sat at 10,538 MB of an 11,458 MB budget with 99 MB free in its
    # blocks, which means textures were being let go and uploaded again, and
    # every re-upload is a read from the disk the title lives on.
    # Measured again while playing with the library warm: the queue sat at
    # 11,265 MB of a 12,767 MB budget with about 1,000 MB free in its blocks,
    # which is VRAM pressure. SCARLETT_TEXTURE_KEEP is an idle timeout that is
    # scaled down under exactly that, so textures were let go and then
    # "uploaded again first_level=0" - which is what a flickering, low-detail
    # surface that resolves a moment later actually is. Its own comment:
    # "with room on the card nothing has to go".
    #
    # 85% once the library is warm. The driver needs card memory to build
    # pipelines, which is why the share is lower before a preload; afterwards
    # it builds few, and the memory is better spent not re-reading textures
    # from the disk the title lives on.
    #
    # Frame generation holds card memory of its own -- the engine has a
    # FRAMEGEN_RESERVE_MB for exactly that, "the card's memory left free for
    # frame generation" -- and takes it while the texture queue is already at
    # its line. So the share goes back to the pre-preload 70 percent while it
    # is on, instead of 85. Not measured: there is no NVIDIA card here, and on
    # AMD it waits on the FidelityFX path. It is the conservative direction.
    $share = if ($RayTracing) { 0.80 }
             elseif ($FrameGen -gt 0) { 0.70 }
             elseif ($warmed -gt 10000) { 0.85 } else { 0.70 }
    $vramBudgetMB = [Math]::Max(2048, [int]($cardMB * $share))
    if ($CardBudgetMb -gt 0) { $vramBudgetMB = [Math]::Max(2048, $CardBudgetMb) }
    Write-Host ("Card memory      {0,8} MB  ({1})" -f $cardMB, $vendor)
} else {
    # Unknown card: let the engine use the system's own budget rather than
    # guess a cap that could be wrong in either direction.
    $vramBudgetMB = 0
    Write-Warning "Card memory could not be read; leaving the card budget to the system."
}

Write-Host ("Texture RAM cap  {0,8} MB ({1})" -f $textureSoftMB, (Switch-Label 'TEXTURE_SOFT_MB'))
if ($lowRam) {
    Write-Host ("Low-RAM profile  on ({0} MB installed): Series S, adaptive give-back," -f $installedRamMB) -ForegroundColor Yellow
    Write-Host  "                 a quarter of RAM kept resident instead of half." -ForegroundColor Yellow
    Write-Host  "                 -NoLowRam turns it off." -ForegroundColor Yellow
}
if ($vramBudgetMB -gt 0) {
    Write-Host ("Card budget      {0,8} MB ({1})" -f $vramBudgetMB, (Switch-Label 'VRAM_BUDGET_MB'))
    # Measured, not reasoned: -CardBudgetMb 8192 on a 16,337 MB card reached
    # "no room, new textures wait" in 54 s, which the default budget never did.
    # Of the line it enforces, 3,425 MB is render targets and card copies, not
    # textures, so the cap comes almost entirely out of streaming headroom. It
    # did save host commit -- 12.04 GB against 13.98 GB at the same age -- so
    # the switch is not useless, just wrong on a card with memory to spare.
    if ($CardBudgetMb -gt 0 -and $cardMB -gt 0 -and $vramBudgetMB -lt ($cardMB * 0.6)) {
        Write-Host ("                 under 60 percent of this card's {0} MB. Measured here at" -f $cardMB) -ForegroundColor Yellow
        Write-Host  "                 8192 MB: textures waited for room within a minute, while" -ForegroundColor Yellow
        Write-Host  "                 3425 MB of the line went to render targets and card copies." -ForegroundColor Yellow
    }
}

# ---------------------------------------------------------------------------
# On a card that is not AMD
# ---------------------------------------------------------------------------
# The memory work is about Windows, not the card: the commit limit, the page
# pool, host texture copies, the working set. None of it is gated on a vendor,
# in this profile or in the engine, and the pool sizes were measured by
# AnyXboxX on an i7-13700KF with an RTX 4070 SUPER. The wave32 fallback turns
# itself on when the card reports 32 lanes, so a 64-lane program run as two
# halves is handled by the engine and not by anything here.
#
# So this very likely runs on a GeForce. It has not been run here, on anything
# but AMD, and no figure in this repository came off one.
#
# One thing is genuinely the card's: the upscaler. -Dlss, -FrameGen and
# -FsrUpscale wire it up, and the block further down states which of the
# engine's requirements are met before the title opens.
if ($vendor -ne 'AMD' -and $vendor -ne 'unknown') {
    Write-Host ""
    Write-Warning ("This profile has only ever been run on AMD. Your card is {0}." -f $vendor)
    Write-Warning "Nothing in the memory work is AMD-gated, so it should work, but no"
    Write-Warning "figure in this repository was measured on your hardware."
    if ($vendor -eq 'NVIDIA') {
        Write-Warning "DLSS and DLSS Frame Generation: -Dlss quality -FrameGen 2, with"
        Write-Warning "-StreamlineDir pointing at your Streamline DLLs. Both are off"
        Write-Warning "unless asked for, and neither has been run here."
        Write-Warning "-CheckUpscaler asks the engine what this PC actually supports."
    }
    Write-Host ""
}
elseif ($vendor -eq 'AMD' -and ($FrameGen -gt 0 -or $FsrUpscale)) {
    # Correcting this repository's own earlier claim. Until 0.3.17 the README
    # and this script said FSR 3 frame generation needs DLSS and therefore
    # does not run on Radeon. The engine says otherwise in as many words: it
    # needs "DLSS upscaling (Quality, Balanced or Performance, not DLAA) or
    # FSR upscaling, on either profile". FSR upscaling is AMD's own path, so
    # the pair runs here. Still unmeasured.
    Write-Host "FSR              AMD's own upscaler and frame generation, not DLSS-gated" -ForegroundColor Cyan
}

# -- Paths ------------------------------------------------------------------
$env:SCARLETT_GAME_DIR  = $Game
$env:SCARLETT_CACHE_DIR = $Cache
# The shader and warm steps below run before the settings are translated; without
# this they filled another cache than the one the game reads.
if ($script:Prefix -ne 'SCARLETT') { Set-Item -LiteralPath ("Env:{0}_CACHE_DIR" -f $script:Prefix) -Value $Cache }
New-Item -ItemType Directory -Force $Cache | Out-Null

# ===========================================================================
# Keeping out of the commit limit
# ===========================================================================
# 1) The page pool, off the Windows commit charge.
#
# A SEC_RESERVE page-file section is charged to the commit limit as soon as it
# is mapped, resident or not: the reference run had 3977 MB of pool mapped for
# 0 MB actually in memory while only 2653 MB were left to commit. A section over
# a sparse file is charged to the file instead, so the same pages cost disk
# rather than commit, and the compiles go through.
#
# The mechanism was already in the engine but gated to Wine
# (xmem.rs: `on_wine().then(|| PAGE_FILES.get())`). patches/0001 lifts the gate;
# the setting stays opt-in behind this variable. The files are created under
# <cache>\physical-pages, delete-on-close.
if (-not $NoFileBacked) {
    if ((Switch-Label 'FILE_BACKED_PAGES') -notlike '*_FILE_BACKED_PAGES') {
        # ScarlettPort's own; foxhound has no equivalent. Say so rather than
        # print a page pool that will not exist.
        Write-Host "Page pool        Windows' own (no file-backed pages on $($rt.Name))" -ForegroundColor DarkYellow
    } elseif ($cFree -lt 24576) {
        Write-Warning ("Under 24 GB free on $cacheDrive ({0} MB): file-backed pages left off." -f $cFree)
    } else {
        $env:SCARLETT_FILE_BACKED_PAGES = '1'
        Write-Host "Page pool        sparse files on $cacheDrive (off the Windows commit limit)" -ForegroundColor Cyan
    }
}

# 2) Real caps on what the layer keeps in RAM.
if ($LeanMemory) { $env:SCARLETT_ALLOCATOR_TRIM_S = '5' }  # 30 by default; 5 is the engine's floor
$env:SCARLETT_TEXTURE_SOFT_MB     = "$textureSoftMB"  # host copies of textures

# On the low-RAM profile, let the engine give back buffers it made ahead when
# the machine is actually short. Opt-in upstream and off by default, and its
# own note is that only idle, never-issued buffers are affected and the
# original path is unchanged -- so it costs nothing until memory is tight. It
# fires under 2 GiB of free physical RAM or 1 GiB of free commit, and holds
# until 3 GiB / 2 GiB. The measured run here sat at 360 MB free, well inside
# that, with this off.
if ($lowRam) { $env:SCARLETT_LOWSPEC_ADAPTIVE = '1' }
$env:SCARLETT_LOWSPEC_SNAPSHOT_MB = '256'             # default keeps 512 MB plus one oversized
$env:SCARLETT_SNAPSHOT_POOL       = '256'             # default 1024
$env:SCARLETT_IDLE_RECLAIM        = '1'               # give back idle lists and buffers
$env:SCARLETT_ALLOCATOR_TRIM      = '1'               # retake command allocators
$env:SCARLETT_MEM_SUBPAGE         = '1'               # fragment physical memory less
$env:SCARLETT_REMAP_LAZY          = '1'               # defer remaps: lower peak
$env:SCARLETT_BUDGET_PACK         = '1'
$env:SCARLETT_SLOT_EVICT          = '1'               # give back unused texture slots

# 3) An explicit card budget. Without it nothing caps the card: the texture
#    queue, the card copies of buffers and the render-target reserve are all
#    sized from this budget.
if ($vramBudgetMB -gt 0) { $env:SCARLETT_VRAM_BUDGET_MB = "$vramBudgetMB" }
# Empty texture blocks kept ready while the card has room, 64 MiB each. The
# engine clamps the value to 64, which is 4 GiB.
#
# This was set to 16 early on, when the card looked like the scarce resource.
# It is not: measured while playing, the pool had been drawn from 391,577
# times, so it runs dry and every upload that finds it empty allocates instead
# of reusing - which is paid in frames. 32 is 2 GiB, which the budget above
# has room for once the library is warm.
#
# Not measured against 16 or 64 here. -SpareBlocks overrides it.
if ($SpareBlocks -gt 0) {
    $env:SCARLETT_SPARE_BLOCKS = "$SpareBlocks"
} else {
    $env:SCARLETT_SPARE_BLOCKS = $(if ($warmed -gt 10000) { '32' } else { '16' })
}

# ===========================================================================
# Picture: what `scarlett play` applies and `scarlett run` does not
# ===========================================================================
# Most missing-geometry symptoms come from pipelines that were never built, not
# from these. But these are the settings upstream settled on for the picture,
# and the `run` path does not set them.
if (-not $NoLook) {
    $env:SCARLETT_BVH_MISS      = '1'   # rays miss every node while the builder is off
    $env:SCARLETT_NAN_SCRUB     = '1'   # NaN/inf in written colours become 0
    $env:SCARLETT_EARLY_DEPTH   = '1'   # pixel programs keep the console's early depth test
    $env:SCARLETT_SAMPLED_MARKS = '1'
    $env:SCARLETT_AMBIENT       = '0.8'
    $env:SCARLETT_AMBIENT_AIR   = '1'
    # Left out: the heap-defragmentation relocation compute and the heat-haze
    # pass. The F1 menu labels the alternative "RUN (SLOWER, SMEARS)", so
    # leaving them out is the tuned choice, not a workaround.
    $env:SCARLETT_LEAVE_OUT     = '02384a60fda6f2d0,731a39171b568298'
}

# ===========================================================================
# Upscaling and frame generation
# ===========================================================================
# Untested in every line of this block: there is no NVIDIA card here, and no
# title profile carrying the upscaler route either, so none of it has been
# seen to do anything. What it does is set the engine's own switches and say,
# before the title opens, which of the engine's requirements are not met --
# because when one is missing the engine goes on without a word and the
# picture is simply unchanged.
$wantsUpscaler = ($Dlss -and $Dlss -ne 'off') -or $FsrUpscale
$wantsFrameGen = $FrameGen -gt 0
if ($wantsUpscaler -or $wantsFrameGen) {
    Write-Host ""
    Write-Host "=== Upscaling (untested: no figure here was measured with any of it) ===" -ForegroundColor Green

    # 1. The route. The engine's own sentence: "DLSS, FSR and frame generation
    #    need a title profile with the upscaler route: none is loaded, the
    #    title's own output and upscaling run." A profile that names shader
    #    roles is not enough; the route lives in its output groups.
    $tomls = @(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'foxhound\profiles\*\profile*.toml'),
                                   (Join-Path (Split-Path $vic -Parent) 'profile*.toml'),
                                   (Join-Path $Game 'profile*.toml'),
                                   (Join-Path $Here 'title\profile*.toml') -ErrorAction SilentlyContinue)
    $route = $null
    foreach ($t in $tomls) {
        if ((Get-Content -LiteralPath $t.FullName -Raw) -match '(?m)^\s*\[\[?output') { $route = $t; break }
    }
    if ($route) {
        Write-Host ("Upscaler route   {0}" -f $route.FullName) -ForegroundColor Cyan
    } else {
        Write-Warning "No title profile with the upscaler route was found, so the engine will"
        Write-Warning "run the title's own output and upscaling and ignore everything below."
        Write-Warning "None is in this repository: profile\title\profile.toml names shader"
        Write-Warning "roles only. This is the requirement that is most likely to be missing."
    }

    # 2. The line of submissions. DLSS Frame Generation refuses without it:
    #    "needs the line of submissions (THIN=1 or ASYNC_SUBMIT=1)". The
    #    stable preset below sets THIN=1, so this holds unless it is changed.
    #    Said rather than assumed, because the refusal is one line in a log.

    # 3. The DLLs. Nothing is downloaded by this profile; supply your own.
    if ($Dlss -and $Dlss -ne 'off') {
        if (-not $StreamlineDir) {
            Write-Warning "-Dlss without -StreamlineDir: the engine looks for Streamline where the"
            Write-Warning "launcher keeps it, and leaves DLSS off if it is not there."
        } elseif (-not (Test-Path -LiteralPath $StreamlineDir)) {
            throw "-StreamlineDir does not exist: $StreamlineDir"
        } else {
            [void](Set-Switch 'STREAMLINE_DIR' $StreamlineDir)
        }
        $env:SCARLETT_DLSS_MODE = $Dlss
        if ($DlssPreset) { $env:SCARLETT_DLSS_PRESET = $DlssPreset }
        Write-Host ("DLSS             {0} ({1})" -f $Dlss, (Switch-Label 'DLSS_MODE')) -ForegroundColor Cyan
        if ($vendor -eq 'AMD') {
            Write-Warning "DLSS asked for on an AMD card. The engine's own answer is to put AMD's"
            Write-Warning "FSR in its place where it can; -FsrUpscale asks for that directly."
        }
        # The mode sets the scene's size, so the output size is the engine's
        # to pick and SCARLETT_RENDER_1080P is left out of this path. The
        # engine also refuses a 1440p output on a title executable that is
        # not the unchanged retail one -- an FPS patch is enough to void it.
    }
    if ($FsrUpscale) {
        $env:SCARLETT_FSR_UPSCALE = '1'
        if ($FidelityFxDir) {
            if (-not (Test-Path -LiteralPath $FidelityFxDir)) { throw "-FidelityFxDir does not exist: $FidelityFxDir" }
            [void](Set-Switch 'FIDELITYFX_DIR' $FidelityFxDir)
        }
        Write-Host ("FSR upscaling    on ({0})" -f (Switch-Label 'FSR_UPSCALE')) -ForegroundColor Cyan
    }

    # 4. Frame generation. Two implementations, one switch: Streamline's on
    #    NVIDIA, AMD's FidelityFX one on Radeon. The engine will not start
    #    either without an upscaler of its own -- "DLSS upscaling (Quality,
    #    Balanced or Performance, not DLAA) or FSR upscaling" -- so DLAA and
    #    bare -FrameGen are both named here rather than left to a log line.
    if ($wantsFrameGen) {
        if (-not $wantsUpscaler) {
            Write-Warning "-FrameGen without an upscaler: the engine needs DLSS at quality,"
            Write-Warning "balanced or performance, or -FsrUpscale, and stays off without one."
        } elseif ($Dlss -eq 'dlaa' -and -not $FsrUpscale) {
            Write-Warning "-FrameGen with DLAA: the engine does not take DLAA as the upscaler"
            Write-Warning "frame generation needs. Add -FsrUpscale or pick another DLSS mode."
        }
        if ($vendor -eq 'AMD' -or $FsrUpscale) { $env:SCARLETT_FSR_FRAMEGEN = '1' }
        $env:SCARLETT_FRAMEGEN        = '1'
        $env:SCARLETT_FRAMEGEN_FRAMES = "$FrameGen"
        # Streamline only sees a present if the swap chain is its proxy.
        if ($vendor -eq 'NVIDIA') { $env:SCARLETT_STREAMLINE_PRESENT = '1' }
        Write-Host ("Frame generation {0} frames shown for each rendered ({1})" -f $FrameGen, (Switch-Label 'FRAMEGEN_FRAMES')) -ForegroundColor Cyan
        Write-Host  "                 the card budget above is lowered to leave it room" -ForegroundColor DarkGray
        Write-Warning "Generated frames are shown, not rendered: a frame-rate figure taken"
        Write-Warning "with this on is not comparable with any figure in this repository."
    }
    Write-Host ""
}

# ===========================================================================
# Stable preset
# ===========================================================================
# The title's own upscaler, which is right when there is no other. With -Dlss
# or -FsrUpscale there is one, and leaving this on would ask the engine for
# both at once.
$env:SCARLETT_OWN_UPSCALER        = $(if ($wantsUpscaler) { '0' } else { '1' })
$env:SCARLETT_NO_WATCHDOG         = '1'   # avoids the crash on a first compile
$env:SCARLETT_RELAY               = if ($Relay) { $Relay } else { '2' }
$env:SCARLETT_TEXTURE_NO_WAIT     = '1'
$env:SCARLETT_WIDE_BACK           = '1'
$env:SCARLETT_CARD_REHASH_RUNS    = '1'
$env:SCARLETT_JOIN_COPIES         = '1'
$env:SCARLETT_INDIRECT_WINDOW     = '1'
$env:SCARLETT_RELAY_COPY          = '1'
$env:SCARLETT_CARD_STEPS          = '2'
$env:SCARLETT_INDIRECT_BATCH      = '2'
$env:SCARLETT_MAP_THREADS         = '1'
# Off unless asked for: it keeps a compute job counting on the card without a
# pause so that its clocks never drop, menus included. The profile sent it to
# every run until 2026-12-23 while its own documents said it did not.
if ($CardAwake) { $env:SCARLETT_CARD_AWAKE = '1' }
if ($MaxRamGb -gt 0) { $env:SCARLETT_MAX_RAM_GB = "$MaxRamGb" } else { Remove-Item Env:SCARLETT_MAX_RAM_GB -ErrorAction SilentlyContinue }
$env:SCARLETT_SHOW_AFTER          = if ($ShowAtOnce) { '0' } else { '1' }
$env:SCARLETT_THIN                = '1'
$env:SCARLETT_UPLOAD_AHEAD        = '4'   # prefetch, to hide seek latency on a hard disk
$env:SCARLETT_JOIN_PARTS          = '16'  # merge more reads (default 8)
$env:SCARLETT_CARD_BUFFERS_MIN_KB = '64'
$env:SCARLETT_TEXTURE_POOL        = '1'
$env:SCARLETT_TEXTURE_CATCHUP     = '1'
# Off in the engine, and its own comment describes the symptom exactly: "a
# texture streamed into pages mapped with another's bytes was read with those,
# and kept them for up to 30 frames after its own texels landed: blocks of noise
# on the shirt of a close-up". Off, a partly mapped texture is re-read every
# 30th frame only; at the frame rates here that is over two seconds of another
# texture's bytes on a character. On, a write the guards see makes it re-read
# the next frame. The cost is real and named upstream: reading around unmapped
# pages is slow, so this trades frame time for a correct picture. On here
# because that is this profile's priority, and `-NoPartialWritten` turns it off.
if (-not $NoPartialWritten) { $env:SCARLETT_PARTIAL_WRITTEN = '1' }
# Off in the engine. Its own words: with very many refreshes in front of a
# submission, "those known to copy nothing are sifted out on all threads before
# Sifting out the refreshes known to copy nothing before the write watch is
# asked ahead. This was on by default here for one release, on the reasoning
# that the engine's own words -- "without it the asking ahead takes all of
# them" -- named the waste the frame line showed, 9,451 of 10,522 items known
# to copy nothing. That reasoning was wrong, and the measurement says so:
#
#   off:  1.40 ms sifting, 9.31 ms copying on the threads, 0 ranges asked ahead
#   on:   1.02 ms sifting, 12.51 ms copying on the threads, 0 ranges asked ahead
#
# The sift exists to lighten the asking ahead, and the asking ahead covers
# **zero ranges** here either way, so there was never any waste for it to
# remove. It is off again, as upstream has it. `-FrontSift` turns it on for
# anyone wanting to repeat the measurement on other hardware; the copying
# figures above are not a clean A/B, because the second run was also a Series X
# with more refreshes in it (8,189 items against 7,863), so read them as "no
# benefit found", not as "it costs 3 ms".
if ($FrontSift) { $env:SCARLETT_FRONT_SIFT = '1' }

# Detiling on the card. Off upstream, so every changed title texture is
# walked element run by element run on the submitting thread and on the
# threads that detile ahead. A run here measured 3.02-4.08 ms a frame for
# 14.6-31.5 textures on the PC, with 0.0 textures and 0 dispatches on the
# card. The card has the room: the same run has it about 62% busy, 26.6 ms
# of a 41.2 ms frame. With this on the PC still asks the write watch, hashes
# the memory and copies it into the staging buffer whole -- only the address
# arithmetic moves. `-NoGpuDetile` turns it off. If the shader cannot be
# made the engine warns and detiles on the PC anyway, so the fallback is the
# upstream behaviour.
if (-not $NoGpuDetile) { $env:SCARLETT_GPU_DETILE = '1' }

if ($GuardHot -gt 0) { $env:SCARLETT_GUARD_HOT = "$GuardHot" }
if ($GuardRestUs -gt 0) { $env:SCARLETT_GUARD_REST = "$GuardRestUs" }
$env:SCARLETT_PRELUDE_UPLOADS     = '1'
$env:SCARLETT_SHOW_NEW_LATER      = '1'
# Upstream's own comment calls leaving this off "a candidate of the flicker at
# scene loads (analysis 6.12)": with it off, a slot leaves the texture queue only
# at its first table read of a frame, so what a shader picking it by index sees
# comes from the draw's own making of it rather than from the pass 8 frames
# later. On, every table read takes the slot out. It needs the queue's marks,
# which are on unless SCARLETT_QUEUE_MARKS=0, so nothing else has to be set.
# Whether it actually removes flicker here is NOT measured: see the README.
$env:SCARLETT_TABLED_REREAD       = '1'
$env:SCARLETT_PIPELINE_BOOK       = '1'   # pipelines made are written down, for `warm`

# The last 12 switches of `scarlett play`'s table.
# `play::offline_defaults()` applies them to `shaders`, `warm` and `preload` but
# NOT to `run`, so the shaders were being built with 12 settings the run did not
# have ("Made as play would ask for them: 12 of play's 48 switches set"). None is
# in the KEYED list, so setting them does not invalidate the shader cache.
$env:SCARLETT_HEAP_SYNC_FIRST     = '1'
$env:SCARLETT_HEAP_SYNC_AT_SUBMIT = '1'
$env:SCARLETT_SYNC_IN_PLACE       = '1'
$env:SCARLETT_SYNC_FINE           = '1'
$env:SCARLETT_SPANS_QUICK         = '1'
$env:SCARLETT_PASSES_HOT          = '1'
$env:SCARLETT_HELPER_PRIORITY     = '1'
$env:SCARLETT_SOFT_VIEWS          = 'copies'
$env:SCARLETT_WC_NO_BACK          = '1'
$env:SCARLETT_WC_NO_BACK_MIN_KB   = '1024'
$env:SCARLETT_TEXTURE_STAGE_MS    = '24'
$env:SCARLETT_TEXSPK_PASS_MS      = '8'

# Settings upstream's tuned table sets to 0 and the earlier profile forced to 1
# (the textures they released made foliage flicker in play).
$env:SCARLETT_SAMPLED_EVICT       = '0'
$env:SCARLETT_LEVELS_ON_DEMAND    = '0'
$env:SCARLETT_POOL_SMALL          = '0'
$env:SCARLETT_RIPE_BLOCKS         = '0'
$env:SCARLETT_QUEUE_HOST_TEXTURES = '0'

# ===========================================================================
# CPU: this is the ceiling, not the card
# ===========================================================================
# Upstream's README: "The processor is the limit, not the graphics card: a frame
# costs about 0.53 core-seconds, 0.16 of it the game's own code." The remaining
# 0.37 is the layer. On 8 cores, even spread perfectly, 0.53/8 = 66 ms, about
# 15 fps. Upstream's stated goal is 30 and the best figure measured anywhere is
# 22. So everything below is about reclaiming CPU time, not flattering the card.
#
# docs/PERFORMANCE_FINDINGS.md section 5, confidence HIGH: SCARLETT_RELAY_COPY=1
# (which this profile sets) costs "48 ms of a 120 ms frame" waiting for seven
# fetches on the drawing queue. The checker that makes a fetch trustworthy
# beside later submissions is FETCH_CHECK, off by default, costing "3-4 ms for
# 96 MB". That document asks in as many words for it to be added to the verified
# preset or for its absence to be explained. It also catches torn constants, so
# it is picture correctness as well.
$env:SCARLETT_FETCH_CHECK         = '1'

# ---------------------------------------------------------------------------
# Worker pool sizes, taken from AnyXboxX (LooperSalty)
# ---------------------------------------------------------------------------
# AnyXboxX is the best-placed project in this space (~24 fps median at Full HD).
# Its runtime descends from Vice-Tay as ScarlettPort's descends from
# VIctory-NVIDIA: same family, same variable names modulo the prefix, and - what
# matters here - the same defaults.
#
# AnyXboxX crates/anyxboxx/src/run/settings.rs, BIG_POOLS (from 16 logical
# CPUs), measured 2026-11-27, same build, one run each, on an i7-13700KF:
#      8/6/4  -> 19.6 fps median, 10th percentile  5.7
#     12/8/6  -> 23.8 fps median, 10th percentile 11.9
# "The landing pool sat full at x3.5-3.7 of 4 threads before, x4.4-5.2 of 6
# after" - the landing pool was saturated, and it was the limiter.
#
# ScarlettPort's defaults are exactly that "before" configuration:
#     THIN_THREADS  8        (list/thin.rs  unwrap_or(8))
#     UNDER_THREADS 6        (land.rs       unwrap_or(6))
#     LAND_THREADS  16/4 = 4 (land.rs       available_parallelism()/4, max 4)
#
# The gain is mostly in the 10th percentile (5.7 -> 11.9): the worst frames,
# which is what you feel as stutter. None of the three is in the KEYED list.
#
# NOT verified on this profile. It is applied on the strength of their
# measurement on a different CPU.
$logicalCpus = [int]$env:NUMBER_OF_PROCESSORS
if ($logicalCpus -ge 16) {
    $env:SCARLETT_THIN_THREADS  = '12'
    $env:SCARLETT_UNDER_THREADS = '8'
    $env:SCARLETT_LAND_THREADS  = '6'
    Write-Host ("Worker pools     12/8/6 (from AnyXboxX, {0} logical CPUs)" -f $logicalCpus) -ForegroundColor Cyan
} else {
    Write-Host ("Worker pools     engine defaults ({0} logical CPUs, under 16)" -f $logicalCpus) -ForegroundColor DarkGray
}
if ($ThinThreads -gt 0) { $env:SCARLETT_THIN_THREADS = "$ThinThreads" }

# Opt-in, confidence MEDIUM, with a risk upstream states plainly: "some 30 ms of
# a 130 ms frame (38 of the 40 waits named)". What can break, per the engine's
# own comment: a constant a flight really writes can be read as it was before
# that flight. Check the picture in new areas before keeping it.
if ($FillTitle) { $env:SCARLETT_FILL_TITLE = '1' }

# SCARLETT_WIDE_SPIN is deliberately left at 0. A helper is woken 95 times a
# frame and spinning would remove that 50 us latency, but it burns CPU, and CPU
# is the scarce resource here. Only A/B it while watching total CPU time, not
# wall time.

# Measurement. The frame line gives the per-part split, including
# "submit: asking the write watch". Without it you are tuning blind.
# Note: SCARLETT_GPU_TIMING forces late_stage()=0 and disables pipelining -
# never use that one to compare frame times.
if ($Measure) {
    $env:SCARLETT_FPS_LINE      = '1'
    $env:SCARLETT_CPU_LOG       = '1'
    $env:SCARLETT_FRAME_SAMPLES = '240'
    Write-Host "Measurement on   frame line + CPU log" -ForegroundColor Cyan
}

# Frame captures, for checking the picture instead of describing it. The engine
# writes half-size PNGs of presented frames; a cutscene's shot lands at the same
# time in every run, not at the same frame, so the window is in seconds after
# the world's first frame of 500 draws or more.
#
# Needs a runtime built with --features diagnostics: a plain build says so and
# captures nothing. The release build has it.
if ($Capture) {
    # $logs is set further down, so build the path from $Here rather than
    # depending on statement order.
    $shots = Join-Path $Here 'logs\captures'
    New-Item -ItemType Directory -Force $shots | Out-Null
    $env:SCARLETT_CAPTURE               = $shots
    $env:SCARLETT_CAPTURE_WORLD         = '1'
    $env:SCARLETT_CAPTURE_WORLD_SECONDS = $CaptureWindow
    $cw = $CaptureWindow -split ','
    $every = if ($cw.Count -ge 3) { [int]$cw[2] } else { 1 }
    Write-Host ("Captures         {0}" -f $shots) -ForegroundColor Cyan
    Write-Host ("                 seconds {0} to {1}, one frame in {2}" -f $cw[0], $cw[1], $every) -ForegroundColor Cyan
    # Saving a PNG of a 4K frame costs milliseconds and megabytes. Below about
    # one frame in 100 that is no longer a measurement aid; it changes what is
    # being measured, and the run's own frame rate stops meaning anything.
    if ($every -lt 100) {
        Write-Warning ("One frame in $every is frequent enough to cost real frame time. The run's own frame-rate figures will not be usable. Pass -CaptureWindow with a larger third number, e.g. '{0},{1},600', if you want to measure speed in the same run." -f $cw[0], $cw[1])
    }
}

# -- RDNA 2 -----------------------------------------------------------------
# Note on wave64: nothing is set here on purpose. This card reports
# "host wave lanes min=32 max=64", so wave64 programs already translate
# natively and SCARLETT_WAVE_WIDE would change nothing. The "64-lane programs
# run as two 32-lane halves" penalty in upstream's notes is NVIDIA's.
#
# The old VICTORY_WAVE32_* and VICTORY_CAPPED_DYNAMIC have no SCARLETT_
# equivalent taking the same value: SCARLETT_FIRSTLANE_OWN is a 0/1 switch, not
# "approx", and SCARLETT_DYNAMIC_SLOTS counts slots, not bytes. Leaving them
# unset keeps the console-faithful behaviour, which is the tested default.
# Late sync. Nothing in the engine gates this on the card's vendor, so the
# claim it carried here ("avoids AMD pipeline stalls") was unsupported and is
# withdrawn. SCARLETT_RELAY=2 alone already selects stage 3; this is explicit.
$env:SCARLETT_LATE_WAIT           = '3'

# -- Pipelines: how long a frame may wait for one ---------------------------
# This is the freeze/pop trade-off, and it is the single most visible setting
# here. When a draw needs a pipeline that is not built yet, the frame waits up
# to this long; past it, the draw is dropped and the object is missing for a
# frame or two.
#
# Measured here while playing: 763 pipelines were built during play at
# make_ms_each=307, with 8 workers. A 750 ms budget turns each of those into a
# visible freeze. 8 ms, which the profile this started from used, drops draws
# before a worker can finish. The engine's default is 500.
#
# So the right value depends on whether a preload has been run. With a warm
# library almost every pipeline already exists and a short wait costs nothing;
# without one, waiting is better than a half-empty picture.
$doneFile = Join-Path $Cache 'pipelines\warm-done.txt'
$bookFile = Join-Path $Cache 'pipelines\known-pipelines.bin'
$warmCount = 0
if (Test-Path $doneFile) { $warmCount = (Get-Content $doneFile -ReadCount 0).Count }
$warmLibrary = $warmCount -gt 10000
# Has the book outgrown the last preload?
#
# Not by modification time: the title writes down every pipeline it asks for
# (SCARLETT_PIPELINE_BOOK), so the book is touched on every run and a time
# comparison says "it grew" after every single launch, including one straight
# after a preload. Compare its size against the size recorded when the preload
# finished, and only call it grown when the difference is worth a rebuild.
$markFile = Join-Path $Cache 'pipelines\preloaded-book-size.txt'
$newBook = $false
if ((Test-Path $bookFile) -and (Test-Path $markFile)) {
    $was = 0
    [void][int64]::TryParse((Get-Content $markFile -Raw).Trim(), [ref]$was)
    $now = (Get-Item $bookFile).Length
    # A megabyte is roughly a thousand pipelines here, which at 307 ms each is
    # five minutes of compiling that would otherwise happen inside frames.
    $newBook = ($was -gt 0) -and (($now - $was) -gt 1MB)
    if ($newBook) { $grownMB = [math]::Round(($now - $was) / 1MB, 1) }
}

if ($PipelineWaitMs -ge 0) {
    $env:SCARLETT_PIPELINE_WAIT_MS = "$PipelineWaitMs"
} elseif ($warmLibrary) {
    $env:SCARLETT_PIPELINE_WAIT_MS = '200'
} else {
    $env:SCARLETT_PIPELINE_WAIT_MS = '750'
}
# Candidate, off in the engine and NOT measured here. Every title list holds a
# host list at all times, recording or not, each with two command allocators
# that keep their largest recording across a reset. With this on, the lists the
# title keeps and does not reset hold nothing.
#
# Not enabled by default, because a memory saving on the list path has not been
# shown here and the frame breakdown does not point at it.
if ($ListLazy) { $env:SCARLETT_LIST_LAZY = '1' }
if ($Lockless) { $env:SCARLETT_REFRESH_LOCKLESS = '1' }

# Deliberately NOT set: SCARLETT_CUT_WRITES. It reads like an optimisation and
# is the opposite. It cuts the host list behind a value write so the value
# lands when the card reaches that point, as on the console - and its own
# comment says "every such write then ends a host list, and each part is a
# submission of its own". That is more submissions, not fewer. It belongs in a
# fix for stale cross-queue reads, not in a speed profile.

$env:SCARLETT_PIPELINE_KEEP_FREE  = '2'   # keep 2 workers for draws that are waiting

Write-Host ("Pipeline wait   {0,8} ms ({1})" -f $env:SCARLETT_PIPELINE_WAIT_MS,
    $(if ($PipelineWaitMs -ge 0) { "you asked" }
      elseif ($warmLibrary) { "$($warmCount.ToString('N0')) prebuilt, so a short wait" }
      else { "nothing prebuilt yet, so wait rather than drop" }))

if ($warmLibrary -and $newBook) {
    Write-Host ("The pipeline book has grown {0} MB since the last preload. Run -Preload again" -f $grownMB) -ForegroundColor Yellow
    Write-Host "to build those out of process, instead of paying for them in frames." -ForegroundColor Yellow
}

# -- Optional ---------------------------------------------------------------
if ($RayTracing) {
    Write-Warning "Ray tracing: upstream marks SCARLETT_BVH_BUILDER as 'still makes stray writes',"
    Write-Warning "and the AMD-first fork that shipped it reported 1.1-1.3 fps. Expect faults."
    $env:SCARLETT_BVH_BUILDER = '1'
}
if ($FastBoot) { $env:SCARLETT_FAST_BOOT = '1' }

$pressFile = Join-Path $Root 'press.txt'
$env:SCARLETT_PRESS_FILE = $pressFile
Set-Content -Path $pressFile -Value '' -NoNewline

$logs = Join-Path $Here 'logs'
New-Item -ItemType Directory -Force $logs | Out-Null

# ===========================================================================
# Shader translation, invalidated when the cache-keying settings change
# ===========================================================================
# The shader cache keys on 46 KEYED switches plus the loop limit. This profile
# changes several of them (BVH_MISS, NAN_SCRUB, SAMPLED_MARKS, EARLY_DEPTH), so
# an old stamp is worthless: fingerprint the values that matter and rebuild when
# the fingerprint moves.
$keyed = @(
    'SCARLETT_BVH_MISS','SCARLETT_NAN_SCRUB','SCARLETT_EARLY_DEPTH',
    'SCARLETT_SAMPLED_MARKS','SCARLETT_BVH_BUILDER','SCARLETT_WAVE_WIDE',
    'SCARLETT_FIRSTLANE_OWN','SCARLETT_HELPER_OWN','SCARLETT_LOOPS_WAVE',
    'SCARLETT_LDS_FIRST_INIT','SCARLETT_LDS_INIT_HOIST','SCARLETT_HDR_CLAMP',
    'SCARLETT_DEFRAG','SCARLETT_SHADER_LOOP_LIMIT','SCARLETT_SHADER_OPT'
) | ForEach-Object { "$_=$([Environment]::GetEnvironmentVariable($_))" }
$fingerprint = [BitConverter]::ToString(
    [Security.Cryptography.SHA256]::Create().ComputeHash(
        [Text.Encoding]::UTF8.GetBytes(($keyed -join "`n")))).Replace('-','').Substring(0,16)

$warmNow = $false
$stamp = Join-Path $logs 'shaders.done'
$stale = $true
if (Test-Path $stamp) {
    $stale = -not ((Get-Content $stamp -Raw) -match [regex]::Escape($fingerprint))
}

if ($Preload -and -not $rt.Tuned) {
    Write-Warning ("{0} has no 'preload' command; that is a ScarlettPort feature. Skipping it." -f $rt.Name)
}
elseif ($Preload -and $script:Prefix -eq 'VICTORY') {
    # victory.exe has `warm`, not `preload`. Done below, once the settings the
    # translations depend on are in place.
    $warmNow = $true
}
elseif ($Preload) {
    # `scarlett preload --all` runs `shaders` then `warm` over the whole book
    # (known-pipelines.bin), each pipeline in its own process. The result is
    # retained by the D3D12 and driver implicit shader cache, so the title does
    # not stop to compile while you play. It happens here, in a process that is
    # not carrying the title's ~20 GB, so the whole commit limit is available.
    #
    # `--all` and not `--used`: `--used` only rebuilds pipelines a run actually
    # drew with, which is a small subset until you have played a long way.
    #
    # Resumable: stop it and the next run continues from warm-done.txt.
    Write-Host ""
    Write-Host "=== Preload: building every known pipeline ===" -ForegroundColor Green
    $book = Join-Path $Cache 'pipelines\known-pipelines.bin'
    $done = Join-Path $Cache 'pipelines\warm-done.txt'
    if (Test-Path $book) {
        Write-Host ("Book:            {0,8} MB (pipelines the title has asked for)" -f [int]((Get-Item $book).Length/1MB))
    }
    if (Test-Path $done) {
        Write-Host ("Already made:    {0,8}    (warm-done.txt)" -f (Get-Content $done -ReadCount 0).Count)
    }
    Write-Host "This takes a while. Ctrl+C is safe: the next run resumes." -ForegroundColor Yellow
    Write-Host "Watch warm-done.txt for progress. host-pipelines.bin is the library and is written once, at the end." -ForegroundColor DarkGray
    Write-Host ""
    $ErrorActionPreference = 'Continue'
    & $vic preload --all
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($code -ne 0) { Write-Warning "scarlett preload returned $code - not fatal, carrying on" }
    $bad = Join-Path $Cache 'pipelines\warm-bad.txt'
    if (Test-Path $done) {
        Write-Host ("Made:            {0}" -f (Get-Content $done -ReadCount 0).Count) -ForegroundColor Green
    }
    if ((Test-Path $bad) -and (Get-Item $bad).Length -gt 0) {
        Write-Warning ("Refused: {0} - see {1}" -f (Get-Content $bad -ReadCount 0).Count, $bad)
    }
    # Record the book's size now, so a later run can tell whether play has
    # found pipelines this preload did not build. Comparing modification times
    # would say yes after every single run, since the title writes the book as
    # it plays.
    if (Test-Path $book) {
        Set-Content -Path (Join-Path $Cache 'pipelines\preloaded-book-size.txt') `
                    -Value ((Get-Item $book).Length) -Encoding ascii
    }
    Set-Content -Path $stamp -Value "$(Get-Date -Format s) $fingerprint"
}
elseif (-not $SkipShaders -and $stale -and -not (Test-Subcommand 'shaders')) {
    # larp translates its shaders inside the run and offers `shader-info` to
    # report on them; there is nothing to call ahead of time. Say so and go on
    # rather than ending the launch over a step this runtime does not have.
    Write-Host ("Shaders          translated by {0} itself (no 'shaders' command to run first)" -f $rt.Name) -ForegroundColor DarkYellow
}
elseif (-not $SkipShaders -and $stale) {
    if (Test-Path $stamp) {
        Write-Host "The cache-keying settings changed: translating again." -ForegroundColor Yellow
    }
    Write-Host "Translating shaders. Do not close this window." -ForegroundColor Cyan
    $ErrorActionPreference = 'Continue'
    & $vic shaders $Game
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($code -ne 0) { throw ("{0} shaders failed (exit {1})" -f $rt.Name, $code) }

    if (-not $SkipWarm -and $script:Prefix -ne 'VICTORY' -and (Test-Subcommand 'warm')) {
        # Measured here on foxhound, which is why this is no longer a bare
        # `warm`. The record held 83,558 pipelines and the driver's cache had
        # none of them for the current key, so every one was being compiled
        # the first time it was drawn, in play. `warm --used` built the 2,079
        # the title draws first in 183 s, none failed, median 81.9 ms per
        # pipeline with a p99 of 13.65 s; the next run then loaded 1,167 from
        # the library instead of compiling them. The whole 83,558 is hours of
        # CPU on the same figures, and has to be redone after a driver update.
        #
        # So the cheap pass is the default and -WarmAll asks for the rest.
        # Only on foxhound: ScarlettPort's `warm` has not been checked for
        # `--used` here, and a flag it does not know would fail the step.
        $warmArgs = @('warm')
        if ($script:Prefix -eq 'VICTORY' -and -not $WarmAll) {
            $warmArgs += '--used'
            Write-Host "Warming the pipelines the title draws first (-WarmAll does all of them)..." -ForegroundColor Cyan
            Write-Host "  measured here: 2,079 of them in 183 s; the full set is hours" -ForegroundColor DarkGray
        } else {
            Write-Host "Warming the recorded pipelines..." -ForegroundColor Cyan
        }
        $ErrorActionPreference = 'Continue'
        & $vic @warmArgs
        $code = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        if ($code -ne 0) { Write-Warning "warm failed (exit $code) - not fatal" }
    }
    Set-Content -Path $stamp -Value "$(Get-Date -Format s) $fingerprint"
    Write-Host "Shaders done." -ForegroundColor Green
}

# ===========================================================================
# Start
# ===========================================================================
if ($NoLaunch -and -not $warmNow) {
    Write-Host ""
    Write-Host "-NoLaunch: stopping before the title starts." -ForegroundColor Cyan
    exit 0
}

$exe = Join-Path $Game $TitleExe
$log = Join-Path $logs ("run-{0}.log" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
$csv = Join-Path $logs ("memory-{0}.csv" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))

Write-Host ""
Write-Host "=== wave64 ===" -ForegroundColor Green
Write-Host ("Runtime          {0}" -f $rt.Name) -ForegroundColor Cyan
if ($rt.Tuned) {
    Write-Host ("Console profile  {0}" -f $Console) -ForegroundColor Cyan
} else {
    Write-Host "Tuning           none - the SCARLETT_* profile is ScarlettPort's" -ForegroundColor Yellow
    Write-Host "Applied anyway   page file, working set, memory sampling, measurement" -ForegroundColor Yellow
    Write-Host "                 Untested on this runtime." -ForegroundColor Yellow
}
Write-Host ("Log              {0}" -f $log) -ForegroundColor DarkGray
if (-not $NoMonitor) { Write-Host ("Memory           {0}" -f $csv) -ForegroundColor DarkGray }
Write-Host ""

# Sample free commit, because that is what decides whether a pipeline gets made.
# Under SCARLETT_COMMIT_FLOOR_MB (4096) every compile is refused.
$monitor = $null
if (-not $NoMonitor) {
    $monitor = Start-Job -ArgumentList $csv -ScriptBlock {
        param($csv)
        'time,free_commit_mb,free_ram_mb,title_private_mb,title_ws_mb' |
            Out-File -FilePath $csv -Encoding utf8
        while ($true) {
            $o = Get-CimInstance Win32_OperatingSystem
            $p = Get-Process -Name 'game_scarlett_master','scarlett' -ErrorAction SilentlyContinue |
                 Measure-Object -Property PrivateMemorySize64, WorkingSet64 -Sum
            $priv = [int](($p | Where-Object Property -eq 'PrivateMemorySize64').Sum / 1MB)
            $ws   = [int](($p | Where-Object Property -eq 'WorkingSet64').Sum / 1MB)
            ('{0},{1},{2},{3},{4}' -f (Get-Date -Format 'HH:mm:ss'),
                [int]($o.FreeVirtualMemory / 1024), [int]($o.FreePhysicalMemory / 1024),
                $priv, $ws) | Add-Content -Path $csv -Encoding utf8
            Start-Sleep -Seconds 5
        }
    }
}

# OS-level redirection, not `*> $log`. Two reasons, both verified:
#  - `*>` writes UTF-16LE, so grep, `Select-String -Pattern` and every other
#    reader match nothing and a full log reads as empty.
#  - the runtime logs to stderr, and PowerShell 5.1 wraps each stderr line of a
#    native executable in a NativeCommandError.
# Start-Process writes both streams as UTF-8 with no wrapper.
# Each runtime takes the title a different way: ScarlettPort wants the
# executable and its own switches, the others take the folder, per their own
# documented command line.
$runArgs = if ($rt.Form -eq 'exe') {
    @('run', "`"$exe`"", '--execute', '--console', $Console)
} else {
    @('run', "`"$Game`"")
}

# larp takes the streaming budget on the command line, not as a switch, and
# its own options.ini names the console's figures while doing so: "a number
# lower than the game's own (6236 as a Series X, 3977 as a Series S)". That
# is the only place in any of these projects where the console's streaming
# budget is written down, which is why it is wired here and nowhere else.
#
# Its warning is worth repeating, because it is the flicker this repository
# set out to avoid: "The game drops texture detail to fit; too low and
# textures load and drop in turn." Untested here at any value.
if ($StreamBudgetMb -gt 0) {
    if ($script:Prefix -eq 'LARP') {
        $runArgs += @('--stream-budget', "$StreamBudgetMb")
        $note = if ($StreamBudgetMb -ge 6236) { 'at or above the title''s own 6236: changes nothing' }
                elseif ($StreamBudgetMb -lt 3977) { 'below the Series S figure of 3977' }
                else { 'between the Series S and Series X figures' }
        Write-Host ("Stream budget    {0,8} MB (--stream-budget, {1})" -f $StreamBudgetMb, $note) -ForegroundColor Cyan
    } else {
        Write-Host ("Stream budget    -StreamBudgetMb is larp's own, not on $($rt.Name)") -ForegroundColor DarkYellow
    }
}

# Title arguments go last, after a bare `--`: the engine's own parser stops
# there (`#[arg(last = true)]`) and the rest reaches the title.
$titleArgList = @()
if ($SkipIntro) { $titleArgList += '-skipToIIS' }
foreach ($a in $TitleArgs) { if ($a) { $titleArgList += $a } }
if ($titleArgList.Count -gt 0) {
    $runArgs += '--'
    $runArgs += $titleArgList
    Write-Host ("Title arguments  {0}" -f ($titleArgList -join ' ')) -ForegroundColor Cyan
    if ($SkipIntro) {
        Write-Host "                 -skipToIIS: straight in, so a run reaches the world unattended" -ForegroundColor DarkYellow
    }
}

$errLog = $log -replace '\.log$', '.err.log'

# The streaming log goes beside this run's other logs, named from the same
# stamp, so a run and its requests stay together.
if ($StreamLog) {
    $env:SCARLETT_DSTORAGE_LOG = $log -replace '\.log$', '.stream.tsv'
    Write-Host "Streaming log    $($env:SCARLETT_DSTORAGE_LOG)" -ForegroundColor Cyan
}

# ---------------------------------------------------------------------------
# Speak the runtime's own language
# ---------------------------------------------------------------------------
# Everything above sets SCARLETT_*, because that is the fork this profile was
# written against. foxhound and VIctory are the same engine under another name
# and their switches are VICTORY_*. ScarlettPort is a fork of that upstream, so
# most names are identical once the prefix is off: of the 110 this profile
# sets, 75 exist in foxhound and 35 are ScarlettPort's own.
#
# Those 35 are not set. Setting VICTORY_GPU_DETILE on a runtime that has never
# heard of it would do nothing while the screen said it was on, which is worse
# than saying plainly that it is unavailable. So they are listed, by name, and
# the list is worth reading: it is what this profile cannot give you on this
# runtime.
#
# The translation happens here, after every switch above has been decided, so
# nothing has to be written twice.
if ($rt.Prefix -and $rt.Prefix -ne 'SCARLETT') {
    $known = $script:Known
    if ($known.Count -eq 0) {
        Write-Warning "No switch list for $($rt.Name); translating every switch and hoping."
    }

    $moved = 0
    $skipped = @()
    foreach ($e in @(Get-ChildItem Env: | Where-Object { $_.Name -like 'SCARLETT_*' })) {
        $bare = $e.Name.Substring('SCARLETT_'.Length)
        Remove-Item -LiteralPath ("Env:{0}" -f $e.Name) -ErrorAction SilentlyContinue
        if ($known.Count -eq 0 -or $known.ContainsKey($bare)) {
            Set-Item -LiteralPath ("Env:{0}_{1}" -f $rt.Prefix, $bare) -Value $e.Value
            $moved++
        } else {
            $skipped += $bare
        }
    }

    Write-Host ''
    Write-Host ("Runtime          {0}" -f $rt.Name) -ForegroundColor Cyan
    Write-Host ("                 {0} settings sent as {1}_*" -f $moved, $rt.Prefix) -ForegroundColor Cyan
    if ($skipped.Count -gt 0) {
        Write-Host ("                 {0} are ScarlettPort's own and are NOT set here:" -f $skipped.Count) -ForegroundColor Yellow
        foreach ($chunk in 0..[math]::Floor(($skipped.Count - 1) / 4)) {
            $line = ($skipped | Sort-Object | Select-Object -Skip ($chunk * 4) -First 4) -join ', '
            Write-Host ("                   {0}" -f $line) -ForegroundColor DarkYellow
        }
    }
    # foxhound's own answers to problems ScarlettPort solves differently, or
    # not at all. Off by default, every one of them, for the reason this
    # repository keeps a "what did not pay" section: a switch turned on from
    # reasoning rather than measurement was wrong here three times today.
    #
    # -TiledWindows is the one to try first. It makes one-sided windows
    # reserved buffers whose 64 KiB pages are given tiles only as they are
    # filled, so a page never written holds no memory. That is the shape of
    # the fix for what MEASUREMENTS.md calls the 24 GB of host-side memory:
    # WDDM charges video memory to the process's commit, and foxhound's own
    # note on TILE_HEAP_MB credits the idea to the XCL project, which is where
    # that reading came from. Untested here, on either runtime.
    if ($TiledWindows) {
        if (Set-Switch 'WINDOWS_TILED' '1') {
            if ($TileHeapMb -gt 0) { [void](Set-Switch 'TILE_HEAP_MB' "$TileHeapMb") }
            Write-Host ("                 tiled windows on ({0})" -f (Switch-Label 'WINDOWS_TILED')) -ForegroundColor Yellow
        } else {
            Write-Host ("                 -TiledWindows: {0}" -f (Switch-Label 'WINDOWS_TILED')) -ForegroundColor DarkYellow
        }
    }
    # foxhound's equivalent of -GuardHot: a block faulting for this long is
    # opened whole instead of a page at a time. Its own figure is up to nine
    # faults where one did, with 2,900 one-page faults a frame at world entry.
    if ($GuardHot -gt 0) {
        if (Set-Switch 'GUARD_PAGES_HOT_MS' "$GuardHot") {
            Write-Host ("                 guard pages hot $GuardHot ms ({0})" -f (Switch-Label 'GUARD_PAGES_HOT_MS')) -ForegroundColor Yellow
        } else {
            Write-Host ("                 -GuardHot: {0}" -f (Switch-Label 'GUARD_PAGES_HOT_MS')) -ForegroundColor DarkYellow
        }
    }
    # The engine's own A/B for the guard rest, which is the answer to the
    # measurement problem this repository kept hitting: page guards are the
    # largest single cost at 38.9-44.1 ms a frame, but comparing two runs is
    # worthless because no two runs load the same scene. The engine's string
    # for this switch reads "the rest of blocks just written by turns", and
    # its sibling VICTORY_GUARD_FIRST=ab says "by turns, 20 seconds each", so
    # one run alternates the behaviour and compares it against itself.
    #
    # Only the switch is wired here. The value convention is read from the
    # engine's own strings, not from documentation, and nothing has been
    # measured with it yet.
    # Without a title profile foxhound's light estimate cannot find the
    # title's light passes, so its own light runs with nothing to stop its
    # rays: dark rooms stay black while every lamp and window blows out.
    # foxhound's own answer for a profile-less run is to find those passes by
    # their shape. Their note says it is off by default because, checked
    # against a profile, it found the wrong ones -- so this is a trade, not a
    # free win, and it is off here unless asked for.
    if ($AmbientShape) {
        if (Set-Switch 'AMBIENT_SHAPE' '1') {
            Write-Host ("                 light passes found by shape ({0})" -f (Switch-Label 'AMBIENT_SHAPE')) -ForegroundColor Yellow
        } else {
            Write-Host ("                 -AmbientShape: {0}" -f (Switch-Label 'AMBIENT_SHAPE')) -ForegroundColor DarkYellow
        }
        Write-Host "                   for a run with no title profile; it can pick wrong passes" -ForegroundColor DarkYellow
    }

    # The two flicker switches above. Both are foxhound's; neither exists on
    # larp or longroad, so Set-Switch drops them there and says so.
    if ($TextureAwayMs -gt 0) {
        if (Set-Switch 'TEXTURE_AWAY_MS' "$TextureAwayMs") {
            Write-Host ("                 a slot streamed out is kept {0} ms before it is given up ({1})" -f $TextureAwayMs, (Switch-Label 'TEXTURE_AWAY_MS')) -ForegroundColor Yellow
            if ($TextureAwayMs -lt 3000) {
                Write-Host "                   below foxhound's own 3000 ms, which was set to cover a 0.3 to 2 s stall" -ForegroundColor Yellow
            }
        } else {
            Write-Host ("                 -TextureAwayMs: {0}" -f (Switch-Label 'TEXTURE_AWAY_MS')) -ForegroundColor DarkYellow
        }
    }
    if ($TextureRoomPercent -gt 0) {
        if ($TextureRoomPercent -lt 50 -or $TextureRoomPercent -gt 97) {
            Write-Host ("                 -TextureRoomPercent {0} is outside foxhound's 50-97; it would be clamped" -f $TextureRoomPercent) -ForegroundColor Yellow
        }
        if (Set-Switch 'TEXTURE_ROOM_PERCENT' "$TextureRoomPercent") {
            Write-Host ("                 textures are let go from {0} percent of the card budget ({1})" -f $TextureRoomPercent, (Switch-Label 'TEXTURE_ROOM_PERCENT')) -ForegroundColor Yellow
            if ($cardMB -gt 0) {
                # foxhound's own default line, so the screen can say whether
                # this is raising it or lowering it.
                $sub  = [Math]::Max(768, [int]($cardMB / 20))
                $def  = [Math]::Max($cardMB - $sub, [int]($cardMB / 100 * 90))
                $defP = [Math]::Round(100.0 * $def / $cardMB, 1)
                $dir  = if ($TextureRoomPercent -gt $defP) { 'later' } elseif ($TextureRoomPercent -lt $defP) { 'EARLIER' } else { 'at the same point' }
                Write-Host ("                   unset it would be {0} percent of this {1} MB card, so this starts eviction {2}" -f $defP, $cardMB, $dir) -ForegroundColor DarkYellow
            }
        } else {
            Write-Host ("                 -TextureRoomPercent: {0}" -f (Switch-Label 'TEXTURE_ROOM_PERCENT')) -ForegroundColor DarkYellow
        }
    }
    # larp's own two answers to the cost this profile measured on foxhound,
    # both quoted from its options.ini rather than guessed.
    #
    # pipeline_hold: "What the first screen waits for: all (every shader the
    # game made before) or drawn (only those drawn in earlier sessions:
    # faster to the menu, the rest is built while you play)." That is the
    # same trade `warm --used` turned out to be worth on foxhound: 2,079
    # pipelines in 183 s against hours for all 83,558. larp defaults to all;
    # this does not change its default, it only lets you ask for the other.
    if ($PipelineHoldDrawn) {
        if (Set-Switch 'PIPELINE_HOLD' 'drawn') {
            Write-Host ("                 first screen waits only for pipelines drawn before ({0})" -f (Switch-Label 'PIPELINE_HOLD')) -ForegroundColor Yellow
        } else {
            Write-Host ("                 -PipelineHoldDrawn: {0}" -f (Switch-Label 'PIPELINE_HOLD')) -ForegroundColor DarkYellow
        }
    }
    if ($GuardRestAb) {
        if ($GuardRestAb -notmatch '^\s*[0-9]+\s*:\s*[0-9]+\s*$') {
            Write-Host ("                 -GuardRestAb '{0}' is not <a>:<b> microseconds; the engine would ignore it" -f $GuardRestAb) -ForegroundColor Red
            Write-Host "                   e.g. -GuardRestAb 500:3000" -ForegroundColor Red
        } elseif (Set-Switch 'GUARD_REST_AB' ($GuardRestAb -replace '\s', '')) {
            $pair = ($GuardRestAb -replace '\s', '').Split(':')
            Write-Host ("                 guard rest {0} us and {1} us by turns every 20 s ({2})" -f $pair[0], $pair[1], (Switch-Label 'GUARD_REST_AB')) -ForegroundColor Yellow
            Write-Host "                   each switch is written to the err log: grep 'guard-rest switch'" -ForegroundColor DarkYellow
        } else {
            Write-Host ("                 -GuardRestAb: {0}" -f (Switch-Label 'GUARD_REST_AB')) -ForegroundColor DarkYellow
        }
    }

    # -- The BCPack table file ---------------------------------------------
    # Without it every BCPack texture is filled with flat grey blocks, which
    # on this title reads as black cutscenes: 2,135 requests and 159 MiB of
    # grey on the run that found this. foxhound used to ship the file and no
    # longer does -- its docs/asset-policy.md forbids it -- so a release
    # folder arrives without it and nothing says why the screen is grey.
    #
    # The file is not in this repository either, and must not be: the same
    # policy applies here. This only POINTS at a copy already on your disk.
    # Nothing is copied and nothing is downloaded.
    $bc = $null
    $beside = Join-Path (Split-Path $vic -Parent) 'bcpack-tables.bin'
    if (Test-Path $beside) {
        # foxhound finds this one on its own; saying so beats setting a
        # variable that changes nothing.
        Write-Host "                 BCPack tables beside the layer (found by foxhound itself)" -ForegroundColor DarkGray
    } else {
        $sp = Split-Path (Split-Path $Here -Parent) -Parent
        foreach ($cand in @((Join-Path $Here 'bcpack-tables.bin'),
                            (Join-Path $sp 'ScarlettPort\engine\crates\scarlett-formats\src\bcpack-tables.bin'))) {
            if (Test-Path $cand) { $bc = $cand; break }
        }
        if ($bc) {
            if (Set-Switch 'BCPACK_TABLES' $bc) {
                Write-Host ("                 BCPack tables {0} ({1})" -f $bc, (Switch-Label 'BCPACK_TABLES')) -ForegroundColor Cyan
            }
        } else {
            Write-Host "                 NO BCPack table file: packed textures will be flat grey," -ForegroundColor Red
            Write-Host "                   which looks like black cutscenes. Put bcpack-tables.bin" -ForegroundColor Red
            Write-Host "                   beside the layer, or name it in VICTORY_BCPACK_TABLES." -ForegroundColor Red
        }
    }

    # -- The pipeline list --------------------------------------------------
    # `victory.exe title-profile pipelines <out>` writes the pipelines earlier
    # runs created. It adds nothing while the cache folder still holds that
    # record -- measured here: 83,558 listed, 83,558 already there, 0 added.
    # It earns its keep after the cache is cleared or on another PC, so it is
    # set only when the file is actually there.
    $plist = Join-Path (Split-Path $vic -Parent) 'pipelines.toml'
    if (Test-Path $plist) {
        if (Set-Switch 'PIPELINE_LIST' $plist) {
            Write-Host ("                 pipeline list beside the layer ({0})" -f (Switch-Label 'PIPELINE_LIST')) -ForegroundColor DarkGray
        }
    }
    Write-Host ''
}

# ---------------------------------------------------------------------------
# Which of the title's programs carry the indirect light
# ---------------------------------------------------------------------------
# With ray tracing off the engine puts an estimate in the place of the light the
# title traces rays for, but it must be told which programs to follow. Untold,
# whatever the sun does not reach is black: people in a cutscene were
# silhouettes. title\profile.toml tells it, by the length and hash of six names.
# A profile of the player's own, installed or beside the engine, wins.
if ($script:Prefix -eq 'VICTORY' -and -not $env:SCARLETT_TITLE_PROFILE_DIR) {
    $own = @(Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'foxhound\profiles\*\profile*.toml'),
                                 (Join-Path (Split-Path $vic -Parent) 'profile*.toml'),
                                 (Join-Path $Game 'profile*.toml') -ErrorAction SilentlyContinue)
    $roles = Join-Path $Here 'title'
    if ($own.Count -eq 0 -and (Test-Path -LiteralPath (Join-Path $roles 'profile.toml'))) {
        $env:SCARLETT_TITLE_PROFILE_DIR = $roles
        Write-Host "Indirect light   its programs are named by profile\title\profile.toml" -ForegroundColor Cyan
    }
}

# ---------------------------------------------------------------------------
# Compiled pipelines are good for one driver and one engine
# ---------------------------------------------------------------------------
# A driver update throws the library away ("rejected; starting an empty one"),
# and the ledger in warm-done.txt goes on saying 88,578. The first run after
# one then compiled everything while the world was drawn: 0.2 fps median over
# three minutes, frames of 10 s, which is the engine's cap on what one frame
# waits for pipelines (run 20261223-215748). So what earlier runs drew first is
# made here, before the game opens, whenever the driver or the engine changed.
if ($script:Prefix -eq 'VICTORY') {
    $drivers = (Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue |
                Where-Object DriverVersion | ForEach-Object DriverVersion | Sort-Object -Unique) -join ','
    $exeInfo = Get-Item -LiteralPath $vic
    $warmKey = '{0}|{1}|{2}' -f $drivers, $exeInfo.FullName.ToLowerInvariant(), $exeInfo.Length
    $warmStamp = Join-Path $Cache 'pipelines\wave64-warm.txt'
    $had = if (Test-Path -LiteralPath $warmStamp) { Get-Content -LiteralPath $warmStamp -TotalCount 1 } else { '' }
    $drawnBefore = Test-Path -LiteralPath (Join-Path $Cache 'pipelines\early-pipelines.txt')
    # What the last runs read first, read into Windows' file cache beside the
    # pipelines (another disk, or none of the processor). wave64 X from 0.3.0
    # has the command; other engines answer with an error and are left alone.
    $preread = $null
    if (-not $NoPreread -and -not $NoLaunch) {
        $ErrorActionPreference = 'Continue'
        & $vic preread --help *> $null
        $has = $LASTEXITCODE -eq 0
        $ErrorActionPreference = 'Stop'
        if ($has) {
            $gb = $PrereadGb.ToString([Globalization.CultureInfo]::InvariantCulture)
            Write-Host "Reading the game's first files ahead (at most $gb GB, 90 s; -NoPreread skips it)..." -ForegroundColor Cyan
            $preread = Start-Process -FilePath $vic -ArgumentList 'preread', '--gb', $gb, '--seconds', '90' -NoNewWindow -PassThru
        }
    }
    if ($warmNow -or ($drawnBefore -and $had -ne $warmKey -and -not $SkipWarm)) {
        if (-not $warmNow) {
            Write-Host "The graphics driver or the engine changed: preparing the pipelines before the game opens." -ForegroundColor Yellow
            Write-Host "A few minutes, once. -SkipWarm skips it, and the game compiles them while you play." -ForegroundColor DarkGray
        }
        $warmArgs = @('warm')
        if (-not $WarmAll) { $warmArgs += '--used' }
        $ErrorActionPreference = 'Continue'
        & $vic @warmArgs
        $code = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        if ($code -eq 0) { Set-Content -LiteralPath $warmStamp -Value $warmKey -Encoding utf8 }
        else { Write-Warning "preparing the pipelines ended with code $code; starting anyway" }
    }
    if ($preread) { $preread.WaitForExit() }
    if ($NoLaunch) { exit 0 }
}

$proc = Start-Process -FilePath $vic `
    -ArgumentList $runArgs `
    -RedirectStandardOutput $log -RedirectStandardError $errLog `
    -NoNewWindow -PassThru

# ---------------------------------------------------------------------------
# Keep the title's memory in RAM
# ---------------------------------------------------------------------------
# The engine has this (`keep_ram`, SCARLETT_KEEP_RAM_GB), and its own comment
# describes this machine exactly: "On a 32 GB PC the game commits about 28 GB;
# when the PC ran low, Windows cut its working set from 15 GB to 2 GB at once
# and the game ran at half speed for minutes while it read its memory back
# from disk."
#
# Measured here: free physical RAM fell to 451 MB with the process at 22,790 MB
# private, and the frame rate collapsed to 4.3 fps with a 759 ms frame.
#
# But `keep_ram()` is called from play.rs's prepare, so it runs for
# `scarlett play` and NOT for `scarlett run`, which is the path this profile
# uses. Setting the variable alone would do nothing. So apply the same call to
# the child ourselves: SetProcessWorkingSetSizeEx with
# QUOTA_LIMITS_HARDWS_MIN_ENABLE (0x1), the maximum left as a hint (0x8).
# Other programs get paged out instead of the title's own memory.
#
# -KeepRamGb 0 turns it off. Windows refuses a figure too large for the PC,
# which is reported rather than hidden.
# Half of installed RAM normally. A quarter on the low-RAM profile: this sets a
# *minimum* working set, so Windows is told to keep that much of the title
# resident and stops trimming it. On 32 GB, 16 GB resident still leaves the
# system room. On 16 GB, 8 GB resident plus the layer's own heap is the whole
# machine, and the thing that gives is everything else the user is running.
if ($KeepRamGb -lt 0) {
    $KeepRamGb = if ($lowRam) { [int]($ramMB / 1024 / 4) } else { [int]($ramMB / 1024 / 2) }
}
if ($MaxRamGb -gt 0 -and $KeepRamGb -gt [int][Math]::Floor($MaxRamGb / 2)) {
    $KeepRamGb = [Math]::Max(1, [int][Math]::Floor($MaxRamGb / 2))
}
if ($KeepRamGb -gt 0 -and $proc) {
    if (-not ('Wave64.Ws' -as [type])) {
        Add-Type -Namespace Wave64 -Name Ws -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError=true)]
public static extern bool SetProcessWorkingSetSizeEx(IntPtr h, UIntPtr min, UIntPtr max, uint flags);
'@
    }
    $min = [uint64]$KeepRamGb * 1GB
    # Without a limit: a hard minimum, a soft maximum. With one: the reverse.
    $max = if ($MaxRamGb -gt 0) { [uint64]$MaxRamGb * 1GB } else { $min * 2 }
    $flags = if ($MaxRamGb -gt 0) { 0x2 -bor 0x4 } else { 0x1 -bor 0x8 }
    try {
        $ok = [Wave64.Ws]::SetProcessWorkingSetSizeEx(
                $proc.Handle, [UIntPtr]$min, [UIntPtr]$max, $flags)
        if ($ok) {
            if ($MaxRamGb -gt 0) {
                Write-Host ("Memory          at most {0} GB of RAM for the game" -f $MaxRamGb) -ForegroundColor Cyan
            } else {
                Write-Host ("Memory          at least {0} GB of the title's memory kept in RAM" -f $KeepRamGb) -ForegroundColor Cyan
            }
        } else {
            Write-Warning ("Windows refused the memory limits ({0} GB kept, error {1}); running without them." -f `
                $KeepRamGb, [Runtime.InteropServices.Marshal]::GetLastWin32Error())
        }
    } catch {
        Write-Warning "Could not set the working set: $($_.Exception.Message)"
    }
}

$proc.WaitForExit()
$exitCode = $proc.ExitCode

if ($monitor) { Stop-Job $monitor -ErrorAction SilentlyContinue; Remove-Job $monitor -Force -ErrorAction SilentlyContinue }

# -- Verdict ----------------------------------------------------------------
$failed = Select-String -Path @($log, $errLog) -Pattern 'host pipelines failed' -ErrorAction SilentlyContinue | Select-Object -Last 1
if ($failed) {
    Write-Host ""
    Write-Warning $failed.Line.Trim()
    if (-not $NoMonitor -and (Test-Path $csv)) {
        $low = (Import-Csv $csv | Measure-Object -Property free_commit_mb -Minimum).Minimum
        Write-Host ("Lowest free commit: {0} MB (compile floor: 4096 MB)" -f $low) -ForegroundColor Yellow
        if ([int]$low -lt 4096) {
            Write-Host "=> Commit is the limit, not the card. Enlarge the page file:" -ForegroundColor Yellow
            Write-Host ("   powershell -ExecutionPolicy Bypass -File `"{0}`"" -f (Join-Path $Here 'configure-pagefile.ps1')) -ForegroundColor Cyan
        } else {
            Write-Host "=> Commit stayed above the floor, so this is not the memory wall. Look elsewhere." -ForegroundColor Yellow
        }
    }
}

if ($exitCode -ne 0) {
    Write-Host ""
    Write-Host ("Exited with code {0}. Last lines:" -f $exitCode) -ForegroundColor Yellow
    Get-Content $errLog -Tail 30 -ErrorAction SilentlyContinue
    Get-Content $log -Tail 10 -ErrorAction SilentlyContinue
}
exit $exitCode
