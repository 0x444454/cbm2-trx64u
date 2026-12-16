# CBM-II GFX Engine (GFXE)

**NOTE:** This applies to the **B-High** machine only.

The GFXE adds a 360x175 chunky-pixel layer with 256 color palette out of 16M possible colors.  
This graphcis layer always sits **under the text layer**.  

You can activate the GFXE in the TRX64 core menu (default is "Off").  
Changing the menu setting hard resets the machine.  

Note that the GFXE is an extension to the Color RAM options, and forces Color RAM to active.  
While Color RAM is also available to Low-Profile machines, GFXE is only available to High-Profile ones.  

When active:
- Bank 0 (originally unused) now exposes the graphics registers, palette and bitmap described below.  
- The $C000-$CFFF RAM is activated and forced to Color RAM (text layer).  
- Both host joysticks are routed to the existing CIA, using the same mapping as P500.

Note: Enabling GFXE is the only way to add joysticks support to B-series. This is to maximize compatibility, as B-series do not normally support joysticks.  

## GFXE map (Bank 0)

Note: Bank-0 is unused by the original B-series machines.

| Addresses | Function |
| --- | --- |
| $0000-$0001 | Original 6509 bank registers |
| $0002-$01FF | Unmapped: reads FF; writes ignored |
| $0202-$02FF | GFXE registers. Reserved registers/bits read $00; writes ignored |
| $0200 | Register VERS |
| $0201 | Register MOD0 |
| $0300-$03FF | Palette Red values (256 entries); value range [0..255] |
| $0400-$04FF | Palette Green values (256 entries) value range [0..255] |
| $0500-$05FF | Palette Blue values (256 entries) value range [0..255] |
| $0600-$FC17 | 360x175 bitmap: 63000 chunky-pixel bytes (palette entry index) |
| $FC18-$FFFF | Spare graphics-bank RAM, may be used for gfx data and future extensions |

B-High with GFX Off and B-Low return FF throughout bank 0 $0002-$FFFF and
ignore writes. P500 retains its normal RAM mapping. KERNAL main-RAM bank
counts remain unchanged. Graphics RAM is separate from B main RAM.

Address of pixel (x,y): $0600 + y*360 + x.  
Each pixel covers 2x2 CRTC text dots, filling the 720x350 text area.  
This means 8x14 GFXE pixels exactly cover one text-mode character. 

## Registers

GFXE registers are only mapped/available if "GFX Engine" is set to On in the core configs.  
All registers are reset to default values after a system reset.  

### `$200`: VERS

The GFXE version (read-only).  
This is an incremental version number, used by software to check GFXE capabilities.  
CBM-II core 0.1.9 has GFXE version = $00.  

### `$201`: MOD0

Main graphics mode register.  
Default value: $00.  

| Bit | 0 | 1 |
| --- | --- | --- |
| 0 | Bitmap hidden; black behind text layer | Bitmap visible behind text layer |
| 1 | Text foreground/background use RGB332 | Text foreground/background use palette indices |
| 2..7| (reserved) | (reserved) |

The text layer is **always** on top of the bitmap layer.  

When Color RAM is enabled for the text layer, the bitmap layer is visible if:
- Text font pixel is 0 **and** text character background color is 0 in Color RAM.

See [Color RAM](ColorRAM.md) for more info on B-series Color RAM feature.  

## Palette

Each RGB component uses a different Bank-0 page: R:[$300-$3FF], R:[$400-$4FF], R:[$500-$5FF].  

On reset:
- All 256 entries are set to emulate a RGB332 framebuffer (so most software won't need to customize the palette).  

## Demo program

Use mandelbr8ge [TBD].


