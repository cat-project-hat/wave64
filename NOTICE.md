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
| [ScarlettPort](https://github.com/ZigZagBoi1/ScarlettPort) | the runtime this profile drives, and the launcher this one started from. Engine commit `75e38d2` (2026-11-30) | GPL-3.0-or-later |
| [VIctory](https://github.com/Marvisak/VIctory) | the base ScarlettPort's engine descends from | GPL-3.0-or-later |
| [VIctory-NVIDIA](https://github.com/trustno1-coder/VIctory-NVIDIA) | the rebase ScarlettPort's current engine is built on | GPL-3.0-or-later |
| [AnyXboxX](https://github.com/LooperSalty/AnyXboxX) | the worker-pool sizes (`BIG_POOLS`, 12/8/6) and the measurement that justifies them | GPL-3.0-or-later |
| [Vice-Tay](https://github.com/TaynanGT/Vice-Tay) | AnyXboxX's own base, where those pool values originate | see upstream |

`patches/0001-file-backed-physical-pages-on-windows.patch` is a derivative of
ScarlettPort's engine source and carries that project's GPL-3.0-or-later terms
and copyright. It is reproduced here as a patch, not as a fork, and is intended
for submission upstream.

## No title material

This repository contains no title code, assets or data, and no console SDK
material. You supply your own copy.

The runtime's cache — `known-pipelines.bin`, `known-shaders.bin` and the
`shaders` folder — holds translated shaders and the pipeline book, which are
**derived works of the title**. They are excluded by `.gitignore`, the release
workflow refuses to package them, and `scripts/check.ps1` fails if any appear.
Do not publish them.
