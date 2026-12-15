# CBM-II for TRX64U-MultiCore

An implementation and extension of the Commodore CBM-II architecture for the C64 Ultimate FPGA,
derived from [Erik Scheffers' CBM-II core for MiSTer](https://github.com/MiSTer-devel/CBM-II_MiSTer)
and adapted to [TRX64U-MultiCore](https://github.com/Jondalar/TRX64U-MultiCore)
using [TRX64U-MC-CoreExample](https://github.com/Jondalar/TRX64U-MC-CoreExample).

## Repository layout

| Location | Contents |
| --- | --- |
| [sources/](sources/) | Complete core/build project: FPGA RTL, application, tests, build scripts and SDK pin. |
| [release/](release/) | Location for the tested `cbm2.cor` core package and accompanying release notices. |
| [docs/](docs/) | Build instructions, features, revision notes, credits, provenance and licensing information. |

## Features

Note: "B-High" stands for B7xx High-Profile series. "B-Low" stands for B7xx High-Profile series. 

- Machines: B-High; B-Low; P500.
- 128, 256, 512 or 896 KiB RAM configurations for all machines.
- New B-High and B-Low RGB332 **Color RAM** for text (256 colors).
- New **[GFX Engine](docs/GFXEngine.md)** (GFXE) with 360x175 chunky-pixel with 256 color palette out of 16M (B-High only). Check demo.
- 2 joystick ports (P500 and B-High with GFXE enabled).
- PRG file direct loading and execution.
- [USBKAV](https://github.com/0x444454/cbm2/tree/main/usbkav)-compatible CBM2 multi-bank file loading and execution.
- Disk images supported: D64, D80 and D82 (currently mounted read-only).
- SID 6581 emulation.
- Selectable Kernal/Char ROM.
- CBM-II keyboard remapped to C64 (including PETSCII). See keymap for details.
- Output scaling mods: Integer (pixel-perfect); Fill (full-screen stretch); Fit (B-High uses nominal MDA PAR 35:54).

## Installation

- Copy `cbm2.cor` to the TRX64 `core` folder, normally `/cores/cbm2.cor`.  
- Supply your own [ROMs](docs/ROMs.md) in the core's ROM folder, normally in `/cores/cbm2/roms/`.  
- Add the core through the TRX64 core menu.  

**Note:** No Commodore ROM, BIOS, proprietary firmware, disk image or game image is included with this core. Supply your own [ROMs](docs/ROMs.md).

## Build from sources

The build project root is `sources/`. From the repository root, a fresh
Ubuntu build with Vivado 2024.1 and Docker is started with:

```sh
./sources/cores/cbm2/build.sh --pack
```

If you already have the FPGA bitstream, and just need to rebuild the app/menu and repackage it, you may skip running Vivado:

```sh
./sources/cores/cbm2/pack.sh /absolute/path/to/cbm2.bit
```

The latter writes `cbm2.cor` beside the supplied bitstream.  
See [BUILD.md](docs/BUILD.md) for prerequisites, checks and exact dependencies.  

## Credits, licensing and source availability

The original MiSTer machine implementation is by **Erik Scheffers** and
contributors. This port also uses the TRX64 PET drive adaptation, T65,
FPGA64, the BBC Micro MC6845 implementation, reDIP SID and other chip cores.
See [CREDITS.md](docs/CREDITS.md) for the authors and projects, and
[PROVENANCE.md](docs/PROVENANCE.md) for exact source commits and port changes.
The [per-file inventory](docs/UPSTREAM_FILES.json) records original and local
hashes and identifies modified files; their original notices are retained.

**The source tree has mixed licenses.** The root [LICENSE](LICENSE) contains
the framework's GPLv3 text; it does not relicense imported files. The applicable
headers and full license copies are described in [LICENSING.md](docs/LICENSING.md).

This is an independent community port, without an endorsement claim by the
upstream authors. Applicable warranty disclaimers remain in the license texts.
