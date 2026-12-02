# Notice

wave64 — an AMD-dedicated profile for the ScarlettPort runtime
Copyright (C) 2026 the wave64 contributors

This program is free software: you can redistribute it and/or modify it under
the terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version.

This program is distributed in the hope that it will be useful, but WITHOUT ANY
WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A
PARTICULAR PURPOSE. See the GNU General Public License in `LICENSE` for more
details, or <https://www.gnu.org/licenses/>.

## Provenance

This work is GPL-3.0-or-later because it configures, patches and borrows from
GPL-3.0-or-later projects. Nothing here is original engine work.

| Project | What came from it | Licence |
|---|---|---|
| ScarlettPort (`ZigZagBoi1/ScarlettPort`) | the runtime this profile drives, and the launcher this one started from. Engine commit `75e38d2` (2026-11-30) | GPL-3.0-or-later |
| VIctory (`Marvisak/VIctory`) | the base ScarlettPort's engine descends from | GPL-3.0-or-later |
| VIctory-NVIDIA (`trustno1-coder/VIctory-NVIDIA`) | the rebase ScarlettPort's current engine is built on | GPL-3.0-or-later |
| AnyXboxX (`LooperSalty/AnyXboxX`) | the worker-pool sizes (`BIG_POOLS`, 12/8/6) and the measurement that justifies them | GPL-3.0-or-later |
| Vice-Tay (`TaynanGT/Vice-Tay`) | AnyXboxX's own base, where those pool values originate | see upstream |

`patches/0001-file-backed-physical-pages-on-windows.patch` is a derivative of
ScarlettPort's engine source and carries that project's GPL-3.0-or-later terms
and copyright. It is reproduced here as a patch, not as a fork, and is intended
for submission upstream.

## Which files are derivative, and which are not

The question "what licence suits this repository" has a factual answer rather
than a preference, and it depends on this split.

**Derivative of GPL-3.0-or-later sources — must be GPL-3.0-or-later:**

| File | Why |
|---|---|
| `patches/0001-file-backed-physical-pages-on-windows.patch` | a diff of `scarlett-hle/src/modules/xmem.rs`. It is that project's source with a change applied. |
| `profile/launch-wave64.ps1` | carries 118 setting values transcribed from the upstream tables, including the whole of `play.rs`'s `SETTINGS` and the pool sizes from AnyXboxX's `settings.rs`. A single value is a fact; the table is the authors' work. |

**Written here, derived from nothing:**

`launcher/Wave64.cs` (1,373 lines), `launcher/build.ps1`,
`launcher/make-icon.ps1`, `scripts/check.ps1`,
`profile/configure-pagefile.ps1`, and the documentation.

The launcher invokes the script as a separate process; it does not link against
any GPL code.

## So why one licence for everything

The original files could carry something more permissive. They are not
licensed separately, for two reasons worth stating rather than leaving to be
inferred:

- Nothing here works without the derivative parts. A permissively licensed
  launcher whose only purpose is to run a GPL script is a distinction with no
  practical consequence for anyone receiving it.
- A mixed-licence repository asks every reader to work out which rule applies
  to which file. One licence, with this table saying where the obligation
  comes from, is easier to comply with and harder to get wrong.

Options that were considered and do not apply:

- **AGPL-3.0** — not reachable from GPL-3.0-or-later. "Or later" permits later
  *versions of the GPL*; the AGPL is a separate licence. Section 13 permits
  linking the two, not relicensing one as the other. There is also no network
  use here for it to address.
- **MIT, Apache-2.0, BSD** — would infringe the copyright of the upstream
  authors for the two derivative files above.
- **A licence chosen for legal protection** — no licence governs a third
  party's copyright, so none affects whether a notice is filed about their
  work. See `DISCLAIMER.md`.

GPL-3.0-or-later is therefore not a choice made here; it is the obligation the
derivative files carry, applied to the whole for clarity.

## No title material

This repository contains no title code, assets or data, and no console SDK
material. You supply your own copy.

The runtime's cache — `known-pipelines.bin`, `known-shaders.bin` and the
`shaders` folder — holds translated shaders and the pipeline book, which are
**derived works of the title**. They are excluded by `.gitignore`, the release
workflow refuses to package them, and `scripts/check.ps1` fails if any appear.
Do not publish them.
