# CBM-II GFX Engine (GFXE)

**NOTE:** This applies to the **B-High** machine only.

The GFXE adds a 360x175 chunky-pixel layer with 256 color palette out of 16M (B-High only).  
This graphcis layer sits under the text layer.  

You can activate the GFXE in the TRX64 menu (default is "Off").  
Changing the menu setting hard resets the machine.  

When active:
- Bank 0 exposes the graphics registers, palette and bitmap described below.  
- $C000-$CFFF RAM is forced to Colors (text layer) and the menu row is locked to Colors.  
- Both host joysticks are routed to the existing CIA, using the same mapping as P500.

## GFXE Bank-0 map

Note: Bank-0 is unused by the original B-series machines.

| Addresses | Function |
| --- | --- |
| $0000-$0001 | Original 6509 bank registers |
| $0002-$01FF | Unmapped: reads FF; writes ignored |
| $0202-$02FF | GFXE registers. Reserved registers/bits read $00; writes ignored |
| $0200 | Register VERS |
| $0201 | Register MOD0 |
| $0300-$03FF | Palette Red, indices 0-255, byte values 0-255 |
| $0400-$04FF | Palette Green, indices 0-255, byte values 0-255 |
| $0500-$05FF | Palette Blue, indices 0-255, byte values 0-255 |
| $0600-$FC17 | 360x175 bitmap: 63,000 palette-index bytes |
| $FC18-$FFFF | Spare graphics-bank RAM, no displayed pixels |

B-High with GFX Off and B-Low return FF throughout bank 0 $0002-$FFFF and
ignore writes. P500 retains its normal RAM mapping. KERNAL main-RAM bank
counts remain unchanged. Graphics RAM is separate from B main RAM.

Bitmap address: $0600 + y*360 + x, for x=0..359, y=0..174. Each pixel covers
2x2 CRTC dots, filling the 720x350 text area. This leaves 1,000 bytes at $FC18-$FFFF; the entire $0600-$FFFF span is
64,000 bytes for a possible future mode. The current mode stays 360x175.
The display-enable origin anchors
both layers; normal 720x400 capture geometry scales them together.

## Registers

### VERS

The GFXE version (read-only).  
Use this to check for capabilities.  
CBM-II core 0.1.9 has GFXE version 0.  

### MOD0

MOD0 resets to 00 on both hard and soft reset. GFXE must be On before
these register accesses have any effect.

| Bit | 0 | 1 |
| --- | --- | --- |
| 0 | Bitmap hidden; black behind transparent text | Bitmap visible using the palette |
| 1 | Text foreground/background use RGB332 | Text foreground/background use palette indices |

Text stays visible when bit 0 is clear, as requested. In either text-color
mode, foreground pixels are opaque, including foreground index 0. Background
index 0 is always transparent: its text palette lookup is skipped even if
palette entry 0 is bright. Nonzero background indices are opaque. A transparent
background reveals the bitmap when bit 0 is set, otherwise black. Bitmap
index 0 is a normal palette color, with no transparency meaning.

Text uses the Color RAM foreground at bank 15 $C000-$C7FF and background at
$C800-$CFFF. Existing reset defaults are foreground FF and background 00.
Cursor and reverse-video pixels follow the text foreground/background selection.

## Palette

Palette entries are 24-bit RGB, stored in three byte-wide dual-port BRAMs.
One port supports CPU/loader access, the other reads all three components
in parallel for the raster. There is no DDR palette lookup. The compositor
selects one final bitmap/text index, then performs a synchronous palette read;
all masks, bypass colors and raster controls have matching pipeline delays.
The lookup sustains the 18 MHz dot stream at the 36 MHz root clock.

On hard/soft reset, all 256 entries are restored to RGB332-equivalent RGB888:

- R = repeat bits 7:5 to fill eight bits.
- G = repeat bits 4:2 to fill eight bits.
- B = repeat bits 1:0 four times.

The reset sweep completes before the guest is released. Soft reset preserves
the bitmap bytes while restoring the palette and clearing MOD0, so software
must set MOD0 bit 0 again to show the retained image. Hard reset clears guest
RAM through the existing application reset path.

Each palette byte can be changed independently. Live writes affect later
raster samples; a three-component color update is not an atomic operation.

## Host framebuffer and dependencies

CBM-II now carries 24-bit RGB through its machine, compositor and frame writer.
The host receives its existing format 2: XRGB8888, four bytes per pixel,
little-endian B, G, R, unused zero byte. No shared host RTL or other core is
modified. The per-core descriptor selects bpp=4.

Four display buffers start at absolute DDR $01800000, spaced $00120000 bytes
apart. Each can hold 720*400*4 = 1,152,000 bytes without overlap. They lie above
both drive-storage ranges and below $02000000. All source geometries use a
four-byte pixel stride: B-High 2880, B-Low 2560, P500 PAL 1536, NTSC 1632 bytes.
B-Low vertical doubling and normal buffer rotation are retained.

The guest bitmap stays in DDR; two small line buffers prefetch rows. It is
not expanded into a full BRAM bitmap or mirrored by each CPU pixel write.
The normal writer captures complete text/bitmap frames. Palette/bitmap changes
while the guest raster runs can produce a frame with different update times.

Existing host limits still apply: 32-bit captures wider than 512 pixels use
horizontal smoothing but no vertical smoothing; nearest scaling works. The
SDK's menu still-picture capture converts to RGB565, while live HDMI retains
all 24 color bits. Neither behavior changes other cores.

## Test image and software compatibility

cores/cbm2/demo/gfx360x175.cbm2 now loads pixels at $0600, then writes 01 to
MOD0. Enable GFXE, load the file and close the menu: color bars, outline
and corner markers appear under normal text. It contains no ROM or program.

Regenerate from the project root:

```sh
python3 cores/cbm2/tools/gfx_pattern.py gfx360x175.cbm2
```

Experimental software using bitmap base $0400 or $0900 must be updated to $0600 and explicitly
enable MOD0 bit 0. The CBM2 loader permits the palette/bitmap/spare ranges and
an exact one-byte MOD0 payload; other reserved-register payloads and execution
at MOD0 are rejected. VERS remains 00 in this development revision.

## Other fixes retained and validation

All earlier LED-access, validation lifecycle, drive/menu, joystick-label,
cartridge, Kernal, SID declaration and video fixes remain. The normal P500
and B-Low paths remain available without GFX. See LED_VALIDATION_FIX.md for
historical investigation details.

Tests cover every palette byte, default/reset colors, MOD0 masks, all four
mode combinations, foreground zero and background-zero transparency, bitmap
bounds, 24-bit frame packing for every Series, forced Colors, joystick swapping,
CPU/loader/raster arbitration and a complete actual 6509/CRTC composite frame.
The native application, descriptor, scaler geometry and RV32/Newlib link are
also checked. Final results are in VALIDATION.txt. FPGA fit, timing, physical
HDMI output and joystick/drive coexistence still need a board build and test.
