# Credits

This project is a TRX64/C64 Ultimate adaptation of existing FPGA implementations.
Original copyright notices and names remain in the files that carry them.
No attribution here implies an endorsement of this port.

| Contribution | Authors / upstream project |
| --- | --- |
| CBM-II machine implementation, 6509, bus/peripheral integration | Erik Scheffers (`eriks5`) and contributors, [CBM-II_MiSTer](https://github.com/MiSTer-devel/CBM-II_MiSTer) |
| TRX64 MultiCore framework, core example and SDK | Alex Damhuis (`Jondalar`) and contributors, [TRX64U-MultiCore](https://github.com/Jondalar/TRX64U-MultiCore), [CoreExample](https://github.com/Jondalar/TRX64U-MC-CoreExample) |
| IEEE drive integration | Erik Scheffers and contributors, PET2001_MiSTer and the TRX64 PET port |
| T65 CPU | Daniel Wallner, Mike Johnson, Wolfgang Scherr and Morten Leikvoll |
| FPGA64 VIC-II, keyboard and color helpers | Peter Wendrich and contributors |
| MC6845 CRTC | Mike Stirling; David Banks (`hoglet`); BBC Micro for Altera DE1 |
| SID lineage | MiSTer/C64 SID contributors; the DAC and filter retain Dag Lem's reDIP SID / CERN-OHL-S-2.0 notices |
| MOS6526 CIA | Rayne; timer/interrupt work by slingshot, as credited in its header |
| VIA6522 | Thomas Skibo |
| M6532 / k7800 RIOT | Jamie Blanks; RRIOT extension by Erik Scheffers |
| MOS6551 UART | Gary Becker / CoCo3FPGA and contributors named in its header |
| Shared FPGA/RISC-V infrastructure | Gideon Zweijtzer / 1541ultimate and contributors |
| HDMI encoder | hdl-util/hdmi contributors, under its retained MIT/Apache-2.0 notices |
| This port and CBM-II extensions | `0x444454/cbm2-trx64u`; see the modification inventory and revision notes |

See [PROVENANCE.md](PROVENANCE.md) and [UPSTREAM_FILES.json](UPSTREAM_FILES.json)
for exact versions and file mappings. Consult source headers for the complete
notices and any additional contributors; this summary does not replace them.
