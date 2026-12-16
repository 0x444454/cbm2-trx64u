## ROM files supplied by the user

If the core is `/cores/cbm2.cor`, its normal ROM folder is
`/cores/cbm2/roms/`.

### System ROMs

The core uses three model-specific boot images, each of size **45056 bytes**:

- `boot0.rom`: P500, with VIC-II video.
- `boot1.rom`: B6xx / Low-Profile B-series models.
- `boot2.rom`: B7xx / High-Profile B-series models.

Each boot image has this layout:

| Offset | Size | P500 (`boot0.rom`) | B-series models (`boot1.rom` / `boot2.rom`) |
| --- | ---: | --- | --- |
| `$0000` | 16 KB | P500 BASIC | B-series BASIC for 128 KB machines |
| `$4000` | 16 KB | A second copy of the same P500 BASIC | B-series BASIC for 256 KB machines |
| `$8000` | 8 KB | P500 Kernal | B-series-model Kernal |
| `$A000` | 4 KB | P500 character ROM | Low-Profile or High-Profile character ROM (they are different) |

You can find firmware files, docs, and more here:

https://zimmers.net/anonftp/pub/cbm/firmware/computers/b/index.html

Use this script to create system ROM files:
```
# P500
cat \
    p500-basic-lo.901236-02.bin \
    p500-basic-hi.901235-02.bin \
    p500-basic-lo.901236-02.bin \
    p500-basic-hi.901235-02.bin \
    kernal.901234-02.bin \
    characters.901225-01.bin \
    > boot0.rom

# B-Low
cat \
    b128-8000.901243-04a.bin \
    b128-a000.901242-04_.bin \
    b256-8000.901241-03.bin \
    b256-a000.901240-03.bin \
    kernal.901244-04b.official.bin \
    characters.901237-01.bin \
    > boot1.rom

# B-High
cat \
    b128-8000.901243-04a.bin \
    b128-a000.901242-04_.bin \
    b256-8000.901241-03.bin \
    b256-a000.901240-03.bin \
    kernal.901244-04b.official.bin \
    characters.901232-02.bin \
    > boot2.rom
```


**Note: P500 BASIC is different from B-series BASIC**  

To construct `boot0.rom`, concatenate the P500's 8 KB BASIC low ROM and 8 KB BASIC
high ROM to form its 16 KB BASIC image, then place that image twice:
once at `$0000` and again at `$4000`.

**Note:** Both "BASIC128" and "BASIC256" for B-series machines are needed (they use RAM differently).  


### Drive ROMs

| Disk image type | Emulated drive | Required DOS ROM | Required controller ROM |
| --- | --- | --- | --- |
| D64 | 4040 | `dos4040.rom`, 12,288 bytes | `ctl4040.rom`, 1,024 or 2,048 bytes |
| D80 / D82 | 8250 | `dos8250.rom`, 16,384 bytes | `ctl8250.rom`, 1,024 or 2,048 bytes |

A 1 KB controller ROM is mirrored to fill the 2 KB controller-ROM area.

These alternative DOS filenames are also accepted:

- For `dos4040.rom`: `dos4040-901468-14-16.bin` or `dos4040`.
- For `dos8250.rom`: `dos1001-901887+8-01.bin` or `dos1001`.

Use this script to create drive ROM files:
```
# 4040 drive
cat 901468-14.bin 901468-15.bin 901468-16.bin > dos4040.rom
cp 901466-04.bin ctl4040.rom

# 8250 drive
cat 901887-01.bin 901888-01.bin > dos8250.rom
cp 901885-04.bin ctl8250.rom
```


In this release, mounted disk images are **read-only** as of now.  
R/W feature needs more careful extended testing.  

**Note:** Both mounted units must use the same drive type: either 4040 or 8250. D80 and D82 images can be mounted together, but a D64 cannot be mixed with D80/D82; eject the other unit before changing drive type.  

No Commodore system or drive ROMs are included in the source archive or core package.  
