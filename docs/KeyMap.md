# CBM-II to C64 keyboard mapping

This guide describes the C64 keyboard mapping used by this CBM-II core.  

CBM-II machines have more keys than a C64, and many symbols are in different positions (especially PETSCII).  
I decided for a C64-centric keymap, with extra (missing) keys to combos.  
If you are used to touch-typing on a CBM-II keyboard, this may cause some confusion. &nbsp; Sorry.  

All CBM-II machines use the same keyboard, so this applies to B-High, B-Low and P500.

## Main keys and editing

| CBM-II key or function | C64 key or combination |
| --- | --- |
| Letters A-Z | Same letter keys |
| Digits 0-9 | Same number keys |
| SPACE | SPACE |
| RETURN | RETURN |
| SHIFT | Either SHIFT key |
| SHIFT LOCK | C64 SHIFT LOCK, which holds SHIFT down |
| CTRL | CTRL |
| Commodore modifier (C=) | C=; graphics combinations are translated as described below |
| RUN/STOP | RUN/STOP |
| DEL (delete) | INST/DEL |
| INS (insert) | SHIFT + INST/DEL; also C= + INST/DEL |
| HOME | CLR/HOME |
| CLR (clear screen) | SHIFT + CLR/HOME; also C= + CLR/HOME |
| Cursor right | CRSR left/right key |
| Cursor left | SHIFT + CRSR left/right; also C= + CRSR left/right |
| Cursor down | CRSR up/down key |
| Cursor up | SHIFT + CRSR up/down; also C= + CRSR up/down |
| ESC | RESTORE + left-arrow key; also CTRL + `:` |
| TAB | RESTORE + CTRL; also CTRL + I |

**Left-arrow key** means the dedicated `←` key beside `1`. It is separate
from cursor-left, which uses SHIFT and the cursor key.

## Combos

I decided to use "RESTORE" as the Combo modifier. That's because it is the only key that is unique to the C64.

Hold RESTORE first, then press the other key.  
RESTORE alone does no action.

| CBM-II function | C64 combo |
| --- | --- |
| ESC | RESTORE + `←` |
| TAB | RESTORE + CTRL |
| RVS: reverse video on | RESTORE + R |
| OFF: reverse video off | RESTORE + O |
| GRAPH: graphics character mode | RESTORE + G |
| NORM: normal character mode | RESTORE + N |
| F1-F9 | RESTORE + [1..9] |
| F10 | RESTORE + 0 |

The CBM-II keys labeled **OFF/RVS** and **NORM/GRAPH** each provide two
functions. The combinations above select those functions directly; an
additional SHIFT is unnecessary.

Use RESTORE + G and RESTORE + N to select the character mode. SHIFT + C=
does not provide an automatic character-mode toggle in this mapping.

## Function keys

The four C64 function keys and their shifted versions can only provide F1-F8.  
CBM-II function key also have F9 and F10.  
RESTORE + a number key makes all F-keys accessible (note that RESTORE+0 is F10).  

| CBM-II function key | C64 function key combination | Alternative |
| --- | --- | --- |
| F1 | F1 | RESTORE + 1 |
| F2 | SHIFT + F1 | RESTORE + 2 |
| F3 | F3 | RESTORE + 3 |
| F4 | SHIFT + F3 | RESTORE + 4 |
| F5 | F5 | RESTORE + 5 |
| F6 | SHIFT + F5 | RESTORE + 6 |
| F7 | F7 | RESTORE + 7 |
| F8 | SHIFT + F7 | RESTORE + 8 |
| F9 | RESTORE + 9 | |
| F10 | RESTORE + 0 | |

## Punctuation and symbols

Use the C64 key legends for the usual punctuation.  
The core translates these to the corresponding CBM-II key combinations.  

| CBM-II character | C64 key or combination |
| --- | --- |
| `!` | SHIFT + 1 |
| `"` | SHIFT + 2 |
| `#` | SHIFT + 3 |
| `$` | SHIFT + 4 |
| `%` | SHIFT + 5 |
| `&` | SHIFT + 6 |
| `'` | SHIFT + 7 |
| `(` | SHIFT + 8 |
| `)` | SHIFT + 9 |
| `+` | `+` key |
| `-` | `-` key |
| `=` | `=` key |
| `*` | `*` key |
| `/` | `/` key |
| `?` | SHIFT + `/` |
| `@` | `@` key |
| `:` | `:` key |
| `;` | `;` key |
| `,` | `,` key |
| `<` | SHIFT + `,` |
| `.` | `.` key |
| `>` | SHIFT + `.` |
| `[` | SHIFT + `:` |
| `]` | SHIFT + `;` |
| `←` | Dedicated `←` key |
| `£` | `£` key |
| `↑` | Dedicated `↑` key |
| `π` | SHIFT + `↑` |

The `↑` key in this table is the symbol key near RETURN, separate from cursor-up.  
The actual glyphs displayed depend on the selected character mode and character ROM.  

## PETSCII graphics

Use C= + letter and SHIFT + letter (in GRAPH mode) for PETSCII graphics, following the graphics legends on the C64 keys.  
The core translates the combinations to the appropriate CBM-II keyboard inputs.  
Their appearance depends on the active character mode and character ROM.  

## Numeric keypad

The C64 has no numeric keypad, and this mapping does not assign a separate set of C64 combinations to the CBM-II keypad.
Use the main number row and operator keys for ordinary text entry.

The dedicated CBM-II keypad keys, including **CE**, **00** and keypad **ENTER**, have no direct C64 bindings.  
Programs that specifically scan keypad keys may therefore need their own keyboard alternatives.  
Main RETURN and the main number keys remain separate CBM-II keys.  

## TRX64 menu

Press the power-switch up to enter the TRX64 menu.  

## Using several keys together

Normal combinations such as SHIFT plus letters are supported. Some C64
combinations require the core to generate different CBM-II modifiers. If
several held combinations require conflicting modifiers, some keys may
be suppressed until the conflicting keys are released.
