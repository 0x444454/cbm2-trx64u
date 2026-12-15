// Modified for the CBM-II TRX64 port; release v0.1.9, 2026-12-15.
// Modified-source location: https://github.com/0x444454/cbm2-trx64u
// Source and changes: docs/PROVENANCE.md and docs/UPSTREAM_FILES.json.
// Original copyright and licence notices are retained below.

package cbm2_types;
typedef struct packed {
   bit       atn;
   bit       eoi;
   bit       srq;
   bit       ren;
   bit       ifc;
   bit       dav;
   bit       ndac;
   bit       nrfd;

   bit [7:0] data;
} st_ieee_bus;

endpackage
