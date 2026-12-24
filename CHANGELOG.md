# Changelog

All notable changes to this profile. Dates are ISO. Figures marked *(here)* were
measured on the single machine described in the README; figures marked
*(upstream)* are quoted from another project on its own hardware.

## Unreleased

## 0.3.18 — 2026-12-24

### Added

- **An upscaler path, for NVIDIA and for AMD.** `-Dlss`, `-DlssPreset`,
  `-StreamlineDir`, `-FrameGen`, `-FsrUpscale`, `-FidelityFxDir`. DLSS and DLSS
  Frame Generation on a GeForce, FSR upscaling and FSR 3 frame generation on a
  Radeon. `SCARLETT_OWN_UPSCALER` goes to 0 when another upscaler is asked for.
  **Untested, all of it**: this machine is AMD and no title profile here carries
  the upscaler route, so none of it has been seen to do anything. The switch
  names are read out of the engine, not guessed; the bare DLSS enable is left
  alone because which values it takes was not established.
- **The launcher names the requirement that is missing.** The engine refuses
  upscaling without a word, so the three things it asks for are checked and
  reported before the title opens: a title profile carrying the upscaler route
  (none is in this repository, and a profile naming shader roles is not one),
  the vendor's DLLs, and the line of submissions. Frame generation behind DLAA
  and `-FrameGen` with no upscaler are named too.
- **`-CheckUpscaler`** runs the engine's own `upscaler-check` and stops: what
  Streamline, DLSS and DLSS Frame Generation this PC has, without the title and
  without this profile. The one thing in the list a GeForce owner can run today.

### Changed

- **The card budget drops to 70 percent with frame generation on**, instead of
  85 once the library is warm. Frame generation holds card memory of its own
  while the texture queue is already at its line. Reasoned, not measured.

### Fixed

- **FSR 3 frame generation does run on Radeon.** This repository said it needed
  DLSS and therefore did not, in the README twice and in the launcher's own
  warning. The engine asks for "DLSS upscaling (Quality, Balanced or
  Performance, not DLAA) **or** FSR upscaling", and FSR upscaling is AMD's own
  path. The claim is withdrawn, not replaced by a measurement.

## 0.3.17 — 2026-12-24

### Fixed

- **The launch ended on larp with `unrecognized subcommand 'shaders'`.** larp has
  no `shaders` command (it translates them in the run and reports with
  `shader-info`), and the step threw instead of being skipped. The script now
  asks the runtime whether it has the command before calling it, for `shaders`
  and for `warm`, and says which step it is leaving out.

## 0.3.16 — 2026-12-23

### Fixed

- **The profile kept the card busy without a pause.** `CARD_AWAKE=1` went to
  every run while the notes said it was off. Now off unless `-CardAwake`.
- **A limit on the game's RAM, 8 GB from the launcher.** `-MaxRamGb` in the
  script, "RAM limit" in the settings. Windows holds it, with any engine;
  wave64 X from 0.2.0 also sends out first the title's pages under textures the card
  has its copy of. It does not lower what the game commits.
- **An attempt at the grey flicker that did not work** (wave64 X 0.2.1). The engine
  shows a new texture as soon as its upload has run instead of counting a second.
  In the game that changed 3 slots of 275,000 (run 232730): the case is rare, and
  the grey stand-in still shows for about one frame on what streams in.
- **Less memory walked to find what the title wrote** (wave64 X 0.2.2, not yet
  run in the game). Windows no longer walks up to 8 MiB between two ranges the
  engine asks about, 512 KiB at most. 19.9 ms against 24.5 in a synthetic
  benchmark *(here)*; that work is a smaller part of a real frame.
- **The game's first files are read ahead** (wave64 X 0.3.0, not yet run in the
  game). The engine writes down what a run reads; the launcher reads it again in
  disk order before the next one opens, beside the pipelines. The first run only
  writes the list. At most 6 GB and 90 s; `-NoPreread` skips it.
- **`-ShowAtOnce`** shows new textures without the grey stand-in. Untested.
- **`drive-to-world.ps1 -Process`** drives an engine that is not `victory`.
- **Black shadows and silhouettes.** With ray tracing off the engine estimates
  the indirect light, but only once told which programs carry it.
  A title profile in `profile/title/` tells it; none is in this repository, and
  without one the shadows stay black. Same cutscene before and after: people were black, and are lit.
- **0.2 fps after a driver update.** A new driver voids the compiled pipelines,
  while the ledger went on counting them as built. They are prepared before the
  game opens whenever the driver or the engine changed (`-SkipWarm` skips it).
- **"Build pipelines" with foxhound's family** called `preload`, a command those
  engines do not have. It calls `warm`.
- **The launcher names the engine it runs.** AnyXboxX's `victory.exe` and
  foxhound's were both shown as "VIctory / foxhound", and a day of measurements
  was filed under the wrong one. The entries of 0.3.15 below about 0.23 cores,
  "21x less CPU", the 32 KiB "ceiling" and the lost device are **AnyXboxX's**;
  see the correction in MEASUREMENTS.md.

### Added

- **The launcher is a launcher.** It lists the engines it finds and switches
  between them, shows frame rate, frame time, RAM, CPU and play time while the
  game runs, stops it cleanly, and sums the session up. "Verify files" works
  with every engine, not ScarlettPort alone.
- **wave64 X 0.1.0**, our own engine, a fork of foxhound 0.8.3, used by default
  when it is in `engine\` beside the launcher.
- `-Relay 0|1|2`, and `profile/drive-to-world.ps1`, which presses through the
  menus and reports frame rate and draws once the world is drawn.

## 0.3.15 — 2026-12-08

### Added

- **The flicker mechanism on foxhound, read out of its source rather than
  guessed.** `victory-gpu` names both halves and counts what each cost it: a
  slot that goes black while the title moves a texture in streaming memory
  (*"faces, books, posters and sleeves for 0.3 to 2 s"*), and host copies
  evicted then uploaded again (*"24,700 (12 GB) had to be made and uploaded
  again"* in one session, 13,000 in another). Two switches answer the first
  and both are already on the right default (`TEXTURE_AWAY_MS=3000`,
  `GONE_NEUTRAL` on), so this profile leaves them alone and says why.
- **`-TextureAwayMs <n>`** raises the 3 s window for a title that stalls
  longer. Values under foxhound's own 3000 are flagged on screen.
- **`-TextureRoomPercent <n>`** sets where eviction starts. The run computes
  foxhound's default line for your card and prints whether your value starts
  eviction `later`, `EARLIER` or `at the same point`. On the 16,368 MB card
  here that default is 95 percent, so upstream's own suggested 94 -- correct
  for the 10 GB card its note was written for -- would make things worse.
  Verified in a dry run.
- Neither option is measured against a flicker count yet. The mechanism and
  the defaults are from source; the before/after is not done.

### Explained

- **Corrected: the world not loading is not only about nobody playing.**
  Tried the keyboard instead of assuming. Input does reach the title once two
  things are right: the render window is `sgaWindowClass`, **not** the
  process's `MainWindowHandle` (which is the `NeptuneOverlay` window), and the
  event needs a real scan code, because the engine's layout is `Scancode` and
  it reads `GetAsyncKeyState` only while focused. With both right, Enter (the
  gamepad A in `FALLBACK_BUTTONS`) moved the readout from a steady 30 fps to
  18/16/14 and back.
- **A ceiling found instead:** *"shader does not translate; its pipelines'
  draws are dropped stage=compute ... GFX10 code at 0x0: compute LDS and wave
  exchange exceed D3D12's 32 KiB limit is not supported"*. D3D12 caps compute
  shared memory at 32 KiB a group; the console's GFX10 allows more. That
  shader cannot be expressed in D3D12 at all, so no switch and no faster PC
  changes it.
- The run then ended with `host GPU device removed ... (0x887A0007)`, five
  minutes after that warning. **Nothing here shows one caused the other** and
  both are recorded as what the run produced.
- `profile/press-a.ps1` is the tool: lists the process's windows with `-List`,
  focuses one by handle, and sends a key with its real scan code.

- **`-SkipIntro` and `-TitleArgs` send arguments to the title itself**, after
  a bare `--`. Same mechanism every layer in this family uses
  (`#[arg(last = true)] title_args`). `-SkipIntro` sends `-skipToIIS`, what
  larp's launcher sends by default.
- **Tested, and it does not reach the world on this title build.** The
  process command line showed `-- -skipToIIS` and the log showed the title
  asking for its arguments, but the screen stayed at 30.0 fps / 13 draws per
  frame. Kept because it is the documented mechanism and costs nothing, not
  because it works here.
- **Why the remaining measurements are blocked, now with numbers.** At that
  screen: 1 host texture copy on the card (174 MB), 0 slots in the texture
  queue, 0 writes behind the guards since the start, the card *"about 2%
  busy"*. The flicker counter emitted nothing over the whole run and the
  guard-rest A/B logged no switch, because `rest()` is only reached when the
  guards are used. The blocker is that nothing is drawn -- not a missing
  switch.
- Separated two figures this file had conflated: at that screen the process
  held 4.5 GB while the system was at 17.8 of 31.9 GB. The profile pins at
  least 16 GB of title memory in RAM, so a system figure is not a process
  figure.

- **foxhound's idle cost was measured, and it is 13x lower than this file
  said.** 0.23 and 0.24 cores over two 25 s windows in its steady state, at a
  menu producing 30.0 fps at 13 draws/frame, with 4,580 MB working set. The
  3.14-core figure was sampled inside the run's first minute and was startup
  work; the entry carried that caveat, and the caveat was right. Every thread
  that used CPU was in a `Wait` state at both samples -- nothing spins, which
  matches the source (foxhound's pools wait on condvars). Against larp-amd at
  the same state that is about **21x less CPU** and a quarter of the memory.
- `profile/idle-threads.ps1` is the sampler used, so the figure can be
  reproduced or disputed: it takes two per-thread CPU snapshots and reports
  the hottest threads, how concentrated the cost is, and each thread's wait
  reason.

- **`-GuardRestAb` never worked, and now the reason is on record.** Its value
  is `<a>:<b>` in microseconds, split on `:` by `victory-gpu/src/watch.rs`;
  anything failing that parse is silently ignored. The two values sent here
  before, `1` and `ab`, both failed it, so both A/B runs were never going to
  log anything. The parameter is now `-GuardRestAb <a>:<b>`, validated before
  it is sent and refused in red otherwise. Verified: `-GuardRestAb 500:3000`
  prints `guard rest 500 us and 3000 us by turns every 20 s`.
- **500:3000 is the pair worth running.** foxhound defaults to 3,000 us but
  shipped 500 in 0.8.3 on one PC's measurement -- *"frame median 1.0 ms less
  (31 of 41 neighbouring 20 s windows)"* and ~10 MB a frame fewer block
  copies -- then reverted *"until it is measured on more"*. Fewer copies is
  less work for the same frame, which is this profile's whole point.
- A comment in the script called page guards *"the largest single cost"* at
  38.9 ms a frame. That is a ScarlettPort figure; on foxhound the same thing
  is 0.5 ms median over 105 samples. MEASUREMENTS.md was corrected earlier,
  the script's own comment was not. It is now.
- `VICTORY_CARD_AWAKE` is **off by default and stays off**: it runs 64 threads
  counting on a compute queue so the driver never lowers the card's clocks.
  Upstream records that with frame generation on it made the game hold
  14.0 fps for whole sessions, because Reflex counts that job as GPU work.

- The harm measured earlier from `-CardBudgetMb 8192` (*"no room, new
  textures wait"*) now has a cause: below the eviction line less 2 percent of
  the budget nothing is let go for ten minutes, and shrinking the budget moves
  that line down under the working set, turning ten minutes of retention into
  1.5 seconds. Headroom is the anti-flicker lever; a smaller budget is the
  opposite of one.

- **A build whose folder holds nothing but the exe is now driven too.** The
  three source-tree signals (`.<name>-root`, `apps\<name>`,
  `<name>.example.toml`) are absent from a release zip, so after they come to
  nothing the script scans the folder, `bin\`, `target\release\` and `runtime\`
  below each for a single exe that is not a launcher or a redistributable, and
  takes the switch prefix from its name. It refuses when two candidates are
  left rather than guess which is the layer. Verified on a fixture holding
  `bin\kestrel.exe` and `bin\launcher.exe`: it picked `kestrel` and skipped the
  launcher.
- **`-EnvPrefix <NAME>`** forces the switch prefix, for a fork that renamed
  its exe but kept the old switch names. Prints a yellow line when in force.

### Fixed

- The "no copy found" error named `SCARLETT_GAME_DIR` and
  `engine\scarlett.toml` whatever runtime was in use. It now names the
  runtime's own prefix.

## 0.3.14 — 2026-12-04

### Added

- **foxhound is driven as a first-class runtime.** Pointing `-ScarlettDir` at
  an unpacked release folder is enough: 53 of this profile's settings are sent
  under foxhound's own `VICTORY_*` names and the 18 that are ScarlettPort's own
  are named on screen rather than set into the void. `foxhound-switches.txt`
  holds the 699 switch names the translation reads, with the command that
  regenerates it.

- **The BCPack table file is found for you.** A foxhound release arrives
  without `bcpack-tables.bin`, and without it every BCPack texture is filled
  with flat grey — on this title, 2,135 requests and 159 MiB of grey, which
  reads as black cutscenes. The script now says so when the file is beside the
  layer, otherwise looks beside itself and in a ScarlettPort checkout next to
  it and names what it found in `VICTORY_BCPACK_TABLES`, and failing that says
  in red what the grey means. Verified *(here)*: **0 flat-grey occurrences**
  against 2,135 before. The file is not in this repository and will not be —
  foxhound's `docs/asset-policy.md` forbids shipping it and the same rule
  applies here; the script only points at a copy already on your disk.

- `VICTORY_PIPELINE_LIST` is set when a `pipelines.toml` is beside the layer.

### Measured

- **`-CardBudgetMb` works, by a third of what was predicted, and it costs.**
  Two runs, same release, same flags but for the budget, sampled at the same
  process ages at the menu *(here)*: the budget fell 5,721 MB and host commit
  fell **1.94 GB** (12.04 GB against 13.98 GB), so card memory does count
  against host commit — but the earlier prediction that commit would fall by
  about as much as the budget was wrong. At 8,192 MB on a 16,337 MB card the
  texture queue reached its line in 54 s and said `no room, new textures wait`,
  which the default budget never did; of that line **3,425 MB is render targets
  and card copies, not textures**. The script now warns under 60 % of the card.

- **The pipeline cache was empty for the current driver key** (`0 made
  before` of 83,558), so every pipeline was being compiled the first time it
  was drawn, in play. `victory.exe warm --used` compiled the 2,079 drawn first
  in **183 s**, none failed, median 81.9 ms, p99 13.65 s, worst 96.4 s. A later
  run loaded 1,167 pipelines from the library instead of compiling them.

- A `pipelines` table generated from the cache record read back as `83558
  listed, 83558 in the record already, 0 added`. **It gained nothing**, as it
  must — it was written from the record it was compared to. It earns its keep
  after the cache is cleared or on another PC.

### Known gap

- foxhound reports `PROFILE not-loaded` and this cannot be fixed from here.
  Its asset policy keeps every title profile out of the repository and out of
  the releases on purpose, so there is none to fetch; it is handed out
  separately through the project's own channels. Without it foxhound runs at
  the game's own 4K output instead of 1440p, with no DLSS, FSR or frame
  generation, and at 30 fps.

## 0.3.11 — 2026-12-02

### Added

- `scripts/stream-on-nvme.ps1`: moves the folders a title streams from onto the
  fastest solid-state drive it finds and replaces each with a directory
  junction, so the game folder reads as before. It counts files and sums bytes
  on both sides before removing anything, and `-Undo` reverses it. It moves
  files and makes links; it does not read, copy or alter any game file's
  contents.

  The reason, measured *(here)* with random 64 KiB reads, the pattern the
  streaming database is read with: a WDC WD4003FZEX at 7,200 rpm served **128
  requests a second (8.0 MB/s)**; the ADATA LEGEND 800 NVMe in the same machine
  served **1,566 a second (97.9 MB/s)**. A factor of 12 in requests served, and
  the request rate is what matters, because the engine's DirectStorage layer
  opens one handle per worker and asks for many small pieces at once. A Series X
  title expects a source that answers at about 2.4 GB/s and has no way to ask
  what it is really reading from: it requests the next piece of terrain on a
  schedule and draws what it has when the piece is late.

  Which folders, read out of a run's log rather than guessed: of 81 distinct
  files opened, every one was under `data\ttdb` (56.8 GiB — terrain 24.0,
  maps 13.3, props 5.7, peds 5.5, the rest 8.3) and `pack` (29.8 GiB). 86.6
  GiB in 67 files, of a 208.8 GiB title. `levels.rpf` (70.9 GiB), `audio.rpf`
  (26.6 GiB) and `movies.rpf` (8.2 GiB) were never opened.

### Changed

- **A Series X is now the default**, with `-SeriesS` to go back; `-SeriesX` is
  accepted and ignored. A run's log showed the title was being told it was a
  Series S. The console is not a cosmetic setting: the title picks its
  resolution and its memory budgets from it, and the engine gives a Series S
  7,776 MiB in one range against a Series X's 10 GiB GPU-optimal plus 3.5 GiB
  standard. Given less, the title streams harder to stay inside it. The
  measured run was committing 25.1 GB against a commit limit of 81.8 GB *(here)*,
  so the roughly 6 GB more has room.

### Not measured

Neither change above has an after-run behind it yet. The drive figures are
measured; their effect on the flickering scenery and the untextured characters
is not.

## 0.3.10 — 2026-12-02

### Added

- `SCARLETT_FRONT_SIFT=1` is now set, with `-NoFrontSift` and a launcher
  checkbox. Upstream leaves it off. Its own doc comment says that with very
  many refreshes in front of a submission, the ones known to copy nothing are
  sifted out on all threads before the write watch is asked ahead, and that
  *"without it the asking ahead takes all of them"*. That is what the frame
  line showed *(here)*: of 7,863 items in a flush, 6,752 known to copy
  nothing, with 9.31 ms a frame copying on the threads, 1.40 ms sifting and
  the ahead-asking covering **0 ranges**. Not yet verified against the
  frame rate.

- `SCARLETT_GPU_DETILE=1` is now set, with `-NoGpuDetile` and a launcher
  checkbox. Upstream leaves it off, so every changed title texture is walked
  element run by element run on the submitting thread and on the threads that
  detile ahead. A run *(here)* measured **3.02–4.08 ms a frame for 14.6–31.5
  textures on the PC, and 0 textures in 0 dispatches on the card**, while the
  same run had the card about 62% busy — 26.6 ms of a 41.2 ms frame. Only the
  layout's address arithmetic moves to the card; the PC still asks the write
  watch, hashes the memory and copies it into the staging buffer whole. The
  engine states that a unit test compares the card path with the PC path byte
  for byte on the software adapter, and that it handles linear and every mode
  without pipe or bank XOR; the only modes this run saw were LINEAR, 4KB_S and
  64KB_D, all of which it handles. If the shader cannot be made the engine
  warns and detiles on the PC, so the fallback is the upstream behaviour. Not
  yet verified against the frame rate.

## 0.3.9 — 2026-12-02

### Added

- `SCARLETT_PARTIAL_WRITTEN=1` is now set, with `-NoPartialWritten` and a
  launcher checkbox to turn it off. Found while reading a live run against a
  report of flickering scenery and characters rendering as untextured polygons.
  The engine leaves it off and its own comment names the symptom exactly: *"a
  texture streamed into pages mapped with another's bytes was read with those,
  and kept them for up to 30 frames after its own texels landed: blocks of noise
  on the shirt of a close-up."* Off, a partly mapped texture is re-read every
  30th frame only; at the frame rates here that is **over two seconds** of
  another texture's bytes on a character. On, a write the guards see makes it
  re-read the next frame. The cost is named upstream — reading around unmapped
  pages is slow — so this trades frame time for a correct picture, which is this
  profile's priority. **Not yet verified against the symptom** *(here)*.

### Measured

- **The card-budget and spare-blocks change worked.** The pending comparison
  finally ran: **14 re-uploads over 77 queue-room samples, 0.18 per sample,
  against a baseline of 406 over 91 samples, 4.46 per sample** — a 25-fold
  reduction. Texture-queue usage sat at 2,741 MB against a line of 13,145 MB
  with `0 refused` by every first-upload room decision, so VRAM pressure is no
  longer a constraint and was not the cause of the remaining visual faults
  *(here)*.
- Dropped draws are no longer a factor either: 4 frames with one dropped draw
  each, across more than 7,556 frames, over 2 distinct pipeline keys *(here)*.

## 0.3.8 — 2026-12-02

### Fixed

- **Withdrew a wrong claim this file made.** The README said the BCPack tables
  "cannot be derived from a dump". That repeated Five Star's wording without
  checking it, and it is not true.
  [`Ahmet-Dedeler/bcpack-rs`](https://github.com/Ahmet-Dedeler/bcpack-rs)
  (MIT or Apache-2.0) holds the complete constant tables as JSON. Its rANS
  entropy tables come from [`microsoft/silicon-rans`](https://github.com/microsoft/silicon-rans)
  commit `2f6827d`, which **Microsoft publishes under MIT** — the opposite of
  undistributable — and are attributed in its `THIRD_PARTY_NOTICES.md`. The
  per-codec dictionaries and rank tables were derived against retail texture
  pools, with byte-identical output reported against a reference decoder on all
  35 BC3, 77 BC4, 333 BC5 and 5,167 BC7 chunks across 57 stores; BC1's index
  codebook is fitted rather than exact (248 of 256 entries agree between two
  independent fits; held-out median 34.7 dB against a 37.9 dB ceiling)
  *(upstream)*.
- Also corrected the inference drawn from that claim. Two obstacles remain and
  are now stated: Five Star accepts one exact file, checked by size and
  SHA-256, so a reconstruction must be byte-identical rather than merely
  correct; and a branch of that project carries a patent note (`US11234023B2`)
  which this project has not evaluated and is not competent to. Not impossible,
  as the README wrongly said; not done either.
- Attempted the reconstruction of `bcpack-tables.bin` and established that it
  cannot work, with the arithmetic rather than an impression. Five Star's
  `BcPackTables.cs` states the layout field by field; working the sections out
  from its constants closes exactly on 77,982 bytes with a clean 116 bytes per
  BC7 entry, which confirms the model. **The BC6H dictionary is 255 × 58 =
  14,790 bytes, 19.0% of the file, and it does not exist publicly**: bcpack-rs
  ships `bc1_quad_table`, `bc1_window`, `bc3`, `bc4`, `bc5` and `bc7` JSON and
  no `bc6h.json`, and its "BC6H entropy solved" refers to the entropy stage, not
  the block dictionary. With an exact-hash gate, a missing fifth is fatal — this
  is not a precision problem a better fit would close. Recorded with the section
  table so the attempt is not repeated, and so it becomes worth repeating at
  once if a BC6H dictionary is ever published.
- `POMXARK/bcpack-gpu-hlsl`, the GPU decoder that led to this, does **not** by
  itself close the gap: its README says some 128-bit block-mode dictionary
  entries remain work in progress, and its 21 bit-exactness tests verify GPU
  output against its own CPU reference on synthetic assets, not against retail
  pages. Recorded so the distinction is not lost.

## 0.3.7 — 2026-12-02

### Added

- `LEGAL.md`: the texts that actually govern, each linked so a reader can check
  it rather than trust a summary. GitHub's DMCA Takedown Policy and
  17 U.S.C. § 512 with the § 512(g)(3) counter-notice route, which is the
  process that reaches a repository hosted in the United States by a US company
  at the request of a US company; France's article L122-6-1 of the Code de la
  propriété intellectuelle (current text as amended by Ordonnance n° 2021-1518
  of 24 November 2021) and Directive 2009/24/EC articles 5–6; who holds what
  (Take-Two/Rockstar in New York, Microsoft for Xbox and the GDK under its own
  EULA, GitHub as host). Article numbers and every URL were checked against
  Légifrance, Cornell LII, EUR-Lex and docs.github.com before being written
  down, not quoted from memory.
- A dated check report. `scripts/check.ps1 -Report <file>` writes the result
  with the commit, the number of tracked files searched and the runner; CI
  passes it, keeps it as an artifact, puts it in the archive and attaches
  `check-report.txt` to the release. The no-title-derived-files claim now
  travels with the thing it is about, as evidence produced by GitHub's runner
  before any dispute rather than a statement made after one.

### Changed

- Said plainly, in three places, what this cannot do: **no wording makes a
  takedown impossible or illegitimate.** Anyone may file a notice about
  anything and GitHub acts before any of it is tested. What a project can do is
  be unfounded on the facts and make those facts checkable.
- Recorded that France's interoperability exception does **not** cover this
  repository. L122-6-1 IV is about decompilation; wave64 decompiles nothing and
  translates no code, so it bears on the runtimes it drives, none of which are
  here. The exception is also narrower than it is usually quoted as being —
  TJ Paris, 28 September 2021 and Cass. civ. 1, 20 October 2011 are cited for
  that, both ways.

## 0.3.6 — 2026-12-02

### Added

- `-Lockless` (**Lockless texture refresh** in the launcher) sets
  `SCARLETT_REFRESH_LOCKLESS=1`, which reads a texture's memory for a refresh
  without the mapping lock. The engine's fast path is epoch-guarded: it reads
  the change counter before and after, gives up if it moved or the read failed,
  keeps streamed mip selection on the locked path, and falls back to that path
  on any failure — so it is an optimistic path with a fallback, not a removed
  guard. It is aimed at the refreshes, 22.1 ms of a 78.8 ms submitting thread.
  Off in the engine and unmeasured here, so off unless asked for *(here)*.

### Changed

- The ceiling section now covers 30 fps as well, with the arithmetic rather
  than an assertion: the submitting thread measured 78.8 ms, of which the
  lists' steps are 37.2 and the refreshes 22.1 (9,451 of 10,522 items "known to
  copy nothing"). Removing **every** one of those milliseconds still leaves
  56.7 ms, which is 17.6 fps, against the 33.3 ms that 30 fps needs. So a
  constant 30 in the open world is out of reach here for the same reason 60 is,
  and `-Lockless` is presented as a smoothness experiment rather than a route
  to it *(here)*.

## 0.3.5 — 2026-12-02

### Added

- VIctory is detected and driven. Its command line is
  `run <exe> --execute --console <model>`, the same shape as ScarlettPort's,
  read from its own `clap` definition rather than guessed, so the existing
  `exe` path runs it unchanged. No tuning: its switches are `VICTORY_*`, every
  switch here is `SCARLETT_*`, and `scripts/check.ps1` fails if a `VICTORY_`
  variable ever appears in this repository.

### Changed

- `SCARLETT_TABLED_REREAD=1` was set with no comment, alone among its
  neighbours. Upstream calls leaving it off "a candidate of the flicker at scene
  loads (analysis 6.12)", so that reasoning is now recorded beside it, together
  with the fact that its dependency `SCARLETT_QUEUE_MARKS` is on unless disabled
  and that its effect here is **not measured**.
- The README now has a flickering-scenery section that separates what is on with
  a reason from what was changed on a hypothesis and never confirmed. The card
  budget at 85% and 32 spare blocks are in the second group: a baseline exists
  (91 queue-room samples, 406 re-uploads, 4.46 per sample) and the comparison run
  has not been completed, so no improvement is claimed.
- Recorded a negative result so it is not repeated: El1xr's measured flicker fix
  (`VICTORY_TABLE_NULL_ONCE`, a diner background dark one frame every ~2 s, 12-19
  times a run, down to none) does not transfer. It only modifies
  `VICTORY_TABLE_DEFER`, and ScarlettPort has no table-defer mechanism — no
  `TABLE_DEFER`, no `TABLE_NULL`, no flicker counter — so the bug it fixes cannot
  occur here. Checked by reading both sources.
- **Three of the four runtimes named here are no longer on GitHub.** Asked
  GitHub directly on 2 December 2026: `ZigZagBoi1/ScarlettPort` **451**,
  `LooperSalty/AnyXboxX` **451**, `ThatRecompDev/five-star-recomp` **404**;
  `xcl-dev/xcl`, `brcly/TuxBox` and `ProjectLeonida/Mandy` answer 200. Take-Two
  notices dated 1 December name the 451s. The dead links are removed rather
  than repointed at mirrors, and the provenance entries in `NOTICE.md` stay:
  GPL attribution does not lapse because a repository was taken down.
- Path A (upstream prebuilt binary) is marked unavailable. The Releases page
  and its API both answer 451, so there is nothing to download and the
  documented `gh attestation verify` has no repository to check against — the
  one guarantee that made an unsigned binary acceptable is gone. Says so
  instead of leaving instructions that cannot be followed.
- Answered "support AnyXboxX" by reading it: AnyXboxX is a 451, its live
  continuation El1xr is GPL-3.0 but is a GUI launcher of its own (`El1xr.exe`,
  `--tab` views, its own settings), so it is wave64's peer and not a runtime to
  hand a folder to, and it carries a full VIctory copy in `third_party/`. What
  wave64 drives instead is the engine both of them run.

## 0.3.4 — 2026-12-02

### Added

- `assets/boot.svg` — the launcher's boot sequence as an animated SVG,
  on the same geometry as the static logo, so it plays once on page load
  and settles into it. It is the README's header image.
- `assets/ceiling.svg` — an animated chart of free Windows commit before
  and after, against the 4,096 MB floor the driver compiler checks. Both
  carry a `prefers-reduced-motion` branch that renders the finished frame,
  and both animate inside an `img` tag, which is how GitHub embeds them.

### Fixed

- Five Star Recomp was looked for at `src\FiveStar.Cli\bin\Release\net8.0`,
  `net9.0` and `net10.0`. None of those exist: the repository sets the artifacts
  output layout, so `dotnet build -c Release` puts the executable at
  `artifacts\bin\FiveStar.Cli\release\fivestar.exe`. Found by building it here
  with .NET SDK 10.0.404 rather than by reading the project file. The launcher
  and the script had drifted apart on this as well — the launcher still said
  `net8.0` and `net9.0` after the script had been corrected *(here)*.
- The launcher's comment said it knew "the same four" runtimes. It knows three.
- This file listed 0.1.0 above 0.3.3. Releases are now newest first.

### Verified

- Five Star Recomp builds clean from source (0 warnings, 0 errors) and its own
  `doctor` reads a Series X dump and names the title and version correctly. It
  then stops on its own prerequisites, which are now written into the README:
  the Microsoft PC GDK, without which every GDK call fails, and BCPack tables,
  without which BC3, BC6H and BC7 pages stay undecoded *(here)*. It has still
  not been run on a title, and the README says so.
- The PC GDK installs from winget as `Microsoft.Gaming.GDK` (2610.0.9661) and
  puts the 64-bit library at `Microsoft GDK\261000\windows\lib\x64`, which is
  where Five Star's locator looks. With it, its `doctor` passes every check here
  but the BCPack tables, which stay a warning on purpose: they are Microsoft's
  format data, cannot be derived from a dump, and neither Five Star nor wave64
  ships them *(here)*.
- `fivestar setup` runs clean on a Series X dump in 22 minutes with the GDK
  installed: dump verified, 25,908 shader programs extracted, the console
  pipeline cache read, and the loader's GDK table built from 416 named thunks
  (408 of them in `libHttpClient.GDK.dll`, 335 named). It then leaves 107.4 GiB
  in its work folder, 106.3 GiB of it exported textures, against the 2.8 GiB its
  own check estimates; and without the BCPack tables 1,985 texture pages are
  skipped outright. The work folder defaults under `%LOCALAPPDATA%`, so moving
  only the `textures` subfolder to a large drive and leaving a junction keeps
  the hot 1.2 GiB of shaders and pipelines on the fast disk, which `--work`
  alone does not. Verified: 355,130 files moved, none failed, and `doctor` still
  reports every step done *(here)*.
- Five Star boots the title on this Radeon card and renders the pre-game screens
  correctly at 3840x2160 over 6,600 presents, 0 faults, 244 warnings. It is not a
  frame-rate comparison: the run never left the brightness calibration screen,
  which waits for a button press, so its 33.3 ms mean interval is the title's own
  30 fps menu cap and says nothing about the open world. 25 of the warnings are
  work skipped — 20 pipelines not built within 60 s of first use, 5 ray-tracing
  stand-ins — one program was refused by its translator ("group of 128 threads
  holds several waves"), and 97 warnings report `native; program wave 64`, so it
  translates wave64 natively on RDNA 2 too. The loader exited 1 with no fault
  recorded; why is not established *(here)*.

## 0.3.3 — 2026-12-02

### Added

- Three Mermaid diagrams in the README: how the pieces fit, what each runtime
  gets, and the two ceilings a driver compile has to clear. The third is the
  whole project in one picture, and that distinction had been buried in prose.
- `-ListLazy`, a memory candidate. Each title list otherwise holds a host list
  at all times with two command allocators. **Off in the engine and unmeasured
  here.**

### Looked at and not changed

Where a frame goes, from the frame line: of 78.8 ms on the submitting thread,
37.2 is the lists' steps, of which 22.1 is refreshes across 10,522 items with
9,451 known to copy nothing, plus 9.7 for copies in card memory and 5.2 asking
the write watch.

Those 22 ms are **not switch-addressable**. The path that identifies the 9,451
is already lock-free and `SCARLETT_LIGHT_REFRESH` is already on, which the
frame line confirms. At about 2 µs per item it is iteration cost.

`SCARLETT_CUT_WRITES` reads like an optimisation and is the opposite: its own
comment says every such write ends a host list and each part becomes a
submission of its own. Left off, with the reason in the script.

## 0.3.2 — 2026-12-02

Cloned XCL, Five Star Recomp and TuxBox and pointed the launcher at them. The
detection paths had been inferred from READMEs rather than read from the code,
and building XCL found three more defects. All of it is corrected here.

### Fixed

- **The D3D12 Agility SDK check ran for every runtime**, so XCL was stopped by
  a ScarlettPort requirement before it started. Gated to ScarlettPort.
- **TuxBox was in the runtime table and should never have been.** It is not a
  launcher: its `build.py` produces DLLs that sit beside the game, which then
  runs under Windows or Proton directly, and the only executable in its
  workspace is `xshader`, a shader compiler. There is no `tuxbox run` and no
  `tuxbox.exe`. Removed from the script, the window and the README.
- **Five Star Recomp's build paths said net8.0 and net9.0.** Its
  `Directory.Build.props` targets `net10.0`. The build also fails here for an
  unrelated reason: it wants SDK 10.0.203 and this machine has 8.0.428.
- **The runtime was only named in the launch banner**, so `-NoLaunch` exited
  before showing which one had been detected.
- A `catch` left over from a signature change returned `false` from a method
  that now returns a string.

### Added

- `-GetD3D12` fetches the Agility SDK from Microsoft's NuGet package into the
  runtime's folder. The DLLs are deliberately **not** committed here:
  upstream's own `BUILDING.md` says "do not commit these DLLs", and a
  repository whose protection is that it holds no binaries should not start
  holding one for convenience.
- Detection tries several candidate paths per runtime, since a built binary
  does not always sit at the repository root.

### Verified

XCL builds (`cargo build --release -p xcl`, 15,043,584 bytes) and the script
reports `Runtime XCL` with `Tuning none` and the three lines saying what it
does and does not apply. Only the plumbing was tested; XCL reads no
`SCARLETT_*` value and no performance claim is made for it.

## 0.3.1 — 2026-12-02

### Added

- **Other runtimes.** The launcher detects XCL, Five Star Recomp and TuxBox
  alongside ScarlettPort. What transfers is the Windows-level work — the page
  file and the commit limit, the minimum working set, the memory sampling and
  the frame measurement — because that is not engine-specific. What does not
  is the tuning: the ~60 `SCARLETT_*` values mean nothing to another runtime,
  and the patch is a diff of ScarlettPort's source. The script says which of
  the two you are getting, launch arguments come from each project's own
  documented command line, and `-Preload` is skipped on runtimes that have no
  such command.

  **Only ScarlettPort has been run here.** The other three are wired from
  their documentation and are untested.

### Fixed

- The window had not been taught the same runtime list as the script, so
  Choose runtime still rejected anything without ScarlettPort's executable: an
  XCL folder would have been refused by the window and accepted by the script.
  One list now serves both.

## 0.3.0 — 2026-12-02

### Corrected

**The 0.2.0 figures were taken from the most favourable run.** Three lines in
the README overstated the result, and this is what the aggregate of every
cadence sample says instead:

| | published | actual |
|---|---|---|
| 10th percentile | 8.3 → 11.5 fps (+39%) | 8.3 → 10.5 fps (+27%) |
| worst sample | 1.5 → 4.8 fps | 1.5 → 1.4 fps, unchanged |
| frames over 100 ms, per sample | 7.6 → 6.2 | 7.6 → 7.0 |

The "after" column had used one 76-sample run; there were 173 samples across
the runs that qualified. The median also fell, 15.6 to 14.4, and the 90th
percentile 24.4 to 21.6. The routes were not identical, so differences of that
size are not conclusive either way — which is now what the README says.

What is not in doubt, because it is counted rather than sampled: pipelines
refused went from 1,402 to 0, and draws dropped in a frame from 478 to 1.

Two figures also appeared twice in the README with different values: host
pipelines refused as both "0" and "838 after the patch alone", and the preload
count as both 88,568 and 83,549. There is now one table and the lower section
points at it.

### Added

- A **Settings** page with every switch the script takes, kept per user. Each
  row says what the setting does and what it costs.
- A **progress bar** for the preload, with a time left measured from the run's
  own rate in a sliding two-minute window. The two preloads here ran at about
  2,400 and about 560 pipelines a minute, so a fixed estimate would have been
  wrong by a factor of four. It says when it is still estimating and when
  nothing has finished for two minutes.
- `-SpareBlocks`. The pool of ready texture blocks had been drawn from 391,577
  times in one session, so it ran dry and uploads allocated instead of
  reusing. 32 once a preload has filled the library, 16 before.
- The launcher names the card's vendor, and on a card that is not AMD says
  plainly that nothing here was measured on it, and what it leaves unused:
  DLSS, and FSR 3 frame generation which needs DLSS and so never runs on
  Radeon.

### Changed

- Card budget 85% of the card once the library is warm, up from 78%. The
  texture queue sat at 11,265 MB of a 12,767 MB budget with about 1,000 MB
  free, which is the VRAM pressure that makes `SCARLETT_TEXTURE_KEEP` scale
  its idle timeout down — so textures were let go and "uploaded again
  first_level=0", which is what a surface that appears coarse and resolves a
  moment later actually is.
- `SCARLETT_LATE_WAIT` carried the comment "avoids AMD pipeline stalls".
  Nothing supports it: `late_stage()` has no vendor condition. Withdrawn.

## 0.2.0 — 2026-12-02

Measured on the same machine as 0.1.0, playing the open world. Two runs,
before and after, 254 and 76 cadence samples.

### Fixed

- **Freezes.** 763 pipelines were being built *during* play at
  `make_ms_each=307`, and `SCARLETT_PIPELINE_WAIT_MS` was 750 — a value set
  when every pipeline was being refused and waiting was the only sane choice.
  With a warm library that value is the freeze. It is now picked from the
  state of the library: 200 ms once a preload has filled it, 750 when nothing
  is prebuilt. `-PipelineWaitMs` overrides it.
- **Physical RAM, not commit.** Free physical RAM fell to 451 MB with the
  process at 22,790 MB private, one compute pipeline was refused and the frame
  rate collapsed to 4.3 fps with a 759 ms frame — while free *commit* never
  fell under 35,000 MB. The texture cap was sized from the commit limit alone,
  so 81,768 MB of commit picked 8,192 MB of host texture copies on a 32 GB
  machine. It is now the lower of the commit tier and a sixth of installed RAM.
- **Working set.** `keep_ram()` runs for `scarlett play` and not for
  `scarlett run`, which is the path this profile uses, so
  `SCARLETT_KEEP_RAM_GB` would have done nothing. The launcher makes the same
  `SetProcessWorkingSetSizeEx` call on the child itself.
- **Book growth detection** compared modification times, and the title writes
  the book as it plays, so the warning fired after every launch. It compares
  sizes against a mark written when the preload finishes.
- **LICENSE** held a notice and a reminder to append the licence text, not the
  text. GitHub reported `NOASSERTION`. `LICENSE` is now the canonical
  GPL-3.0 text and `NOTICE.md` carries the copyright and provenance.

### Added

- A **Choose runtime** tile. Tested as a new user receives the archive:
  running the launcher answered "ScarlettPort not found ... set SCARLETT_DIR",
  which is a dead end for someone who has just unzipped a download.
- An application icon, drawn from the same mark the window paints, at nine
  sizes, embedded with `/win32icon`.
- A boot screen with a sound synthesised in code rather than shipped.
- Card budget 78% of the card once the library is warm, 70% before: the
  texture queue sat at 10,538 MB of an 11,458 MB budget with 99 MB free, so
  textures were being let go and uploaded again from the disk.

### Measured

| | before | after |
|---|---|---|
| samples | 254 | 76 |
| median | 15.6 fps | 14.8 fps |
| 10th percentile | 8.3 fps | **11.5 fps** |
| minimum | 1.5 fps | **4.8 fps** |
| frames over 100 ms, per sample | 7.6 | **6.2** |
| pipelines built in play, per sample | 4.2 | **2.7** |
| pipelines refused | 2 | **0** |

The median did not improve; it moved from 15.6 to 14.8, which is within the
spread of two sessions that were not the same route. What moved is the floor:
the 10th percentile rose by 39% and the worst sample went from 1.5 fps to 4.8.
This set of changes made the game steadier, not faster, and the numbers are
here rather than summarised so that can be checked.

### Changed since the first release

- A **Choose runtime** tile and a **Choose folder** tile, both validated and
  remembered per user: running the launcher used to answer "ScarlettPort not
  found ... set SCARLETT_DIR", which is a dead end for someone who has just
  unzipped a download.
- `-Capture` writes PNGs of presented frames, so the picture can be looked at
  rather than described. Used here to check characters, faces, text, lighting
  and foliage on real frames.
- An application icon at nine sizes, drawn from the same mark the window
  paints, and a boot screen with a sound synthesised in code.
- `LICENSE` is the canonical GPL-3.0 text; it previously held a notice and a
  reminder to append the text, which was missed, and GitHub reported
  `NOASSERTION`. `NOTICE.md` carries the copyright and provenance.
- `DISCLAIMER.md` sets out what is and is not in this repository in terms a
  reader can verify.

### Upstream

On 2026-12-01 GitHub processed a DMCA notice from Take-Two against
`ZigZagBoi1/ScarlettPort` and its fork network of 282 repositories. The
runtime this profile configures is no longer reachable there, along with the
four projects it descends from or borrows from. This repository is not a fork
and was not part of that network. Dead links are removed; the names stay, as
the GPL requires attribution.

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
