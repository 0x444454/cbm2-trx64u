# Color RAM extension

Color RAM adds per-character foreground and background RGB332 colors.

**Note:** This is a B-series (High-Prof or Low-Profile) extension only. The P500 always uses VIC-II Color RAM.  

The $C000-$CFFF range in Bank-15 is normally unused, so the CBM-II core allows using it for normal RAM, or Color RAM (TRX64 core setting).  
This doc discusses the "Color RAM" setting.  

With Color RAM, each text character can have its own foreground and background independent colors.  
There are 256 different colors.

## Enable Color RAM

Color RAM defaults to Off for compatibility reasons (though I never had a compatibility problem keeping it on :-).  

In the TRX64 core menu, set **$C000-$CFFF RAM** to **Colors**, then reset.  
Screen chars will now appear in white.  

| Menu setting | What's in Bank 15 `$C000-$CFFF` |
| --- | --- |
| Off | No RAM: reads return `$FF`; writes have no effect as in the original machine |
| On | 4 KB of ordinary RAM; text stays monochrome green |
| Colors | 2 KB of foreground colors and 2 KB of background colors |

On reset, Color RAM foreground is initialized to `$FF` and background to `$00`.


## Where to write

These addresses are all in **bank 15** (`$0F`), the bank containing the B-series screen and I/O.

| Address | Size | Purpose |
| --- | ---: | --- |
| `$C000-$C7FF` | 2048 bytes | Foreground colors |
| `$C800-$CFFF` | 2048 bytes | Background colors |
| `$D000-$D7FF` | 2048 bytes | Character codes (same as original machine) |

Note that the 80x25 display only shows 2000 chars. The 48 remaining bytes of each area are currently unused.  

One full byte per character is used in each area.  
**Note:** This is different than the VIC-II Color RAM (i.e. P500 and C64).  

If you change the CRTC screen start address, colors will follow the corresponding screen-mem locations.  
Calculate the offset from that start address and wrap it at 2048:

```text
offset = (start + row*columns + column) & $07FF
```

## Choosing a color

The default format is **RGB332**: 3 bits of red, 3 of green, and 2 of blue.  

| Bits | Component | Allowed values |
| --- | --- | --- |
| 7-5 | Red | 0-7 |
| 4-2 | Green | 0-7 |
| 1-0 | Blue | 0-3 |

```text
color = red * 32 + green * 4 + blue
```

Use these values directly if you only need the basic colors:

| Color | Byte |
| --- | --- |
| Black | `$00` |
| Red | `$E0` |
| Green | `$1C` |
| Blue | `$03` |
| Yellow | `$FC` |
| Magenta | `$E3` |
| Cyan | `$1F` |
| White | `$FF` |

These are RGB332 values, **not Commodore VIC-II color numbers**.  
Note that $00 for a char background means **transparency** when the Hi-Profile framebuffer is enabled.  

## Writing from a 6509 program

The bank matters. `STA $C000` writes to the current **execution bank**.
If your program runs in Bank 1, that instruction writes Bank 1 RAM.

To reach Bank 15 without moving your program:

1. Save the current value of `$01`, the 6509 indirect-bank register.
2. Write `$0F` to `$01`.
3. Use `LDA (pointer),Y` or `STA (pointer),Y` for bank-15 accesses.
4. Restore `$01` when finished.

The pointer itself remains in your program's zero page. You do not need to change `$00`, the execution-bank register.

This example program writes an A in yellow on a red background:

```
; Note: MY_PTR is a two-byte pointer in zero page used by your program.

yellow_a:
        sei                ; Disable interrupts to avoid KERNAL IRQ conflicts.
        lda $01            ; Get and save current indirect bank (notice the absence of "#" :-).
        pha
        lda #$0f
        sta $01            ; Set indirect bank to 15.

        ldy #$00           ; Y=0. Note: Y is required for indirect bank addressing.

        lda #$00
        sta MY_PTR
        lda #$c0
        sta MY_PTR+1       ; ptr = $C000: foreground of first cell
        lda #$fc
        sta (MY_PTR),y     ; Foreground = Yellow

        lda #$c8
        sta MY_PTR+1       ; ptr = $C800: background of first cell
        lda #$e0
        sta (MY_PTR),y     ; Background = Red

        lda #$d0
        sta MY_PTR+1       ; ptr = $D000: character of first cell
        lda #$01           ; "A"
        sta (MY_PTR),y     ; screen code $01 = A (not PETSCII $41)

        ; Restore indirect bank.
        pla
        sta $01

        cli                ; Re-enable interrupts.
        rts
```

## Clearing, scrolling and reset

Character RAM and color RAM are independent. Writing a character does not change its colors.  
The Kernal text routines have no idea what color is, let alone Color RAM :-).   
So don't expect colors to scroll with text or be handled by the Kernal editor.  


## Optional: Color RAM with GFX Engine

This section only applies to **B-series High-Profile with GFX Engine On**.  

Text layer Color RAM is still in bank 15.  
GFXE adds a control byte called **MOD0** at **bank 0 `$0201`**:  

| MOD0 | Text colors | Bitmap |
| --- | --- | --- |
| `$00` | Fixed RGB332 | Hidden |
| `$01` | Fixed RGB332 | Visible |
| `$02` | Programmable palette | Hidden |
| `$03` | Programmable palette | Visible |

Bit 0 controls bitmap visibility.  
Bit 1 makes each Color RAM byte a palette index instead of a fixed RGB332 color.  

The shared palette has 256 entries, each with an eight-bit red, green and
blue component. For index `n`, write:

| Bank 0 address | Component | Value range |
| --- | --- | --- |
| `$0300 + n` | Red | 0-255 |
| `$0400 + n` | Green | 0-255 |
| `$0500 + n` | Blue | 0-255 |

For example, to make palette entry 5 orange, write `$FF` to bank 0 `$0305`, `$80` to `$0405`, and `$00` to `$0505`.  
Select MOD0 to `$02` or `$03`, then write `$05` to a cell's foreground byte.  

If you are using BASIC, you can use the `POKE` command, but be sure to select the proper bank with the `BANK` command first.  
E.g.:
```
0 REM *** THIS IS FOR HIGH-PROFILE WITH GFXE ENABLED ***
10 BANK 0
20 POKE 773,255     :REM $0305 - ENTRY 5 RED
30 POKE 1029,128    :REM $0405 - ENTRY 5 GREEN
40 POKE 1285,0      :REM $0505 - ENTRY 5 BLUE
50 POKE 513,2       :REM $0201 - PALETTE TEXT, BITMAP HIDDEN
60 BANK 15
70 POKE 49152,5     :REM $C000 - FOREGROUND INDEX 5
80 POKE 51200,0     :REM $C800 - BACKGROUND ZERO
90 POKE 53248,1     :REM $D000 - SCREEN CODE FOR A
```

### Showing the bitmap through text

With GFX Engine enabled, the background value `$00` is **transparent** regardless of palette color 0 values:  

- Foreground text dots are always opaque, even when their color byte is `$00`.
- Background `$00` shows the bitmap beneath it, or black if the bitmap is hidden.
- Changing palette entry zero does not change this rule.
- All other background values are opaque.

These rules apply with either fixed RGB332 or palette-based text colors.  
With background `$00`, SPACE reveals the bitmap and reverse SPACE draws a solid foreground block.

