## Retained terms

| Component | Recorded terms / local evidence |
| --- | --- |
| Framework, example and files explicitly marked `GPL-3.0` | [Root LICENSE](../LICENSE); per-file notices and `sources/blocks/*/FROM` |
| MiSTer machine and PET drive files explicitly saying “version 2” | GPL-2.0-only as written, with no “or later” added by this port; [GPLv2 text](licenses/GPL-2.0-only.txt) and the original source headers |
| Other MiSTer files without a separate grant in their headers | Preserve the original headers and upstream repository GPLv2 text; this port makes no extra per-file relicensing claim |
| `mc6845.vhd` | Custom BSD-style notice with non-commercial and no-fee conditions; [complete notice](licenses/MC6845-NONCOMMERCIAL.txt) |
| `ieee_drive/M6532.sv` | Jamie Blanks' k7800, CC-BY-NC-4.0; [license](licenses/CC-BY-NC-4.0.txt); Erik Scheffers' RRIOT-extension credit retained |
| `sid/sid_dac.sv`, `sid/sid_filter.sv` | CERN-OHL-S-2.0; [license](licenses/CERN-OHL-S-2.0.txt), original Dag Lem notices, and modified-source location retained |
| T65 | BSD-style per-file notices; [retained notice](licenses/T65-BSD.txt) |
| MOS6551 | CoCo3FPGA BSD-style notices; [retained notice](licenses/MOS6551-BSD.txt) |
| VIA6522 | Thomas Skibo's BSD-style notice; [retained notice](licenses/VIA6522-BSD.txt) |
| Host and icepi HDMI encoder files | Original MIT / Apache-2.0 files in `sources/blocks/host/hdmi_enc/` and `sources/blocks/icepi/hdmi/` |
| Vendored 1541ultimate infrastructure | Retained [GPLv3 text](../sources/blocks/gideon/LICENSE.txt) and per-file notices |
| Downloaded SDK and linked libraries | Their own license/NOTICE files; exact dependency in [SDK_SOURCE.md](SDK_SOURCE.md) |

Names above are relative to `sources/cores/cbm2/rtl/` unless otherwise stated.
The exact mappings, pristine hashes and changed status are in [UPSTREAM_FILES.json](UPSTREAM_FILES.json).
For source redistribution, retain the upstream headers, license copies, attribution, disclaimers and change notices.
No original grant has been broadened or deleted.
