# Source provenance and port changes

Repository/source location: [0x444454/cbm2-trx64u](https://github.com/0x444454/cbm2-trx64u).
This is a separately maintained community port, not the original MiSTer core or an official MultiCore release.

## Exact source pins

| Material | Original version / record |
| --- | --- |
| MiSTer CBM-II machine files | [MiSTer-devel/CBM-II_MiSTer at `d43d7dbe32e4348845c561ec28a59e7162f06e97`](https://github.com/MiSTer-devel/CBM-II_MiSTer/tree/d43d7dbe32e4348845c561ec28a59e7162f06e97) |
| TRX64 PET IEEE drive and bridge imports | [Jondalar/TRX64U-MultiCore at `a00e4fae176946d5767cce7afa0fd9d3352d1dcc`](https://github.com/Jondalar/TRX64U-MultiCore/tree/a00e4fae176946d5767cce7afa0fd9d3352d1dcc) |
| CoreExample starting point | [Jondalar/TRX64U-MC-CoreExample at `351c032421b55586a56571007950be952472fefd`](https://github.com/Jondalar/TRX64U-MC-CoreExample/tree/351c032421b55586a56571007950be952472fefd) |
| Vendored framework folders | Their individual `FROM` files, including commit `f598d1f3baf9a6aadff3e106cd68b59fd2707c36` for the imported host/common/contract snapshot |
| SDK | SDK 0.6.3-3b30599c; source commit `3b30599c3be9c7a59d17c8484bf43ae9591150ee`; [SDK_SOURCE.md](SDK_SOURCE.md) |
| Build images | Digest pins in [sources/ci/images.env](../sources/ci/images.env) |

## Machine and drive inventory

[UPSTREAM_FILES.json](UPSTREAM_FILES.json) maps all 36 machine/drive imports to their exact original path and immutable commit URL.

Reviewable diffs against those pinned originals are included as:

- [MiSTer machine changes](upstream-diffs/mister-machine.patch).
- [TRX64 PET drive changes](upstream-diffs/trx64-pet-drive.patch).
- [TRX64 PET bridge changes](upstream-diffs/trx64-pet-bridge.patch).

The MiSTer-specific HPS interface, scaler, Altera PLL/SDRAM control and RAM wrappers are not used in this C64 Ultimate build.
The machine implementation, chip cores and retained notices come from the paths listed in the inventory.

