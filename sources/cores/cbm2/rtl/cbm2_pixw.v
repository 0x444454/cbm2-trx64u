// SPDX-License-Identifier: GPL-3.0-or-later
// Made from the example core's file (cores/example/rtl/example_pixw.v). Owned by this core, yours to change; it is not part of the host contract.
//
// The frame writer of the CBM-II core: the picture as an XRGB8888 frame buffer in the DDR2 for the host's pixel layer (blocks/host/pix_layer.v),
// four buffers (the layer shows one, the app flips on the frame-done report, the core writes the next buffer in the ring). The raster
// (cbm2_dots.v) starts a row at the first pixel after HBlank, the first row is the first line after VBlank ends.
//
// What this file fixes (your core changes them or keeps them knowingly):
//   - XRGB8888, 4 bytes a pixel. COLS/LINES describe the maximum allocation.
//     Runtime row pitch matches video.geometry: both B profiles use COLS,
//     P500 PAL 384, P500 NTSC 408. Source lines are doubled only for B-Low.
//   - COLS is a multiple of 8 (a row is whole 16-byte words, so every row starts 16-byte aligned, as the host's layer wants) and at most 1016
//     (the word counter has 8 bits). Any other COLS stops the elaboration: the module `cbm2_pixw_COLS_is_not_supported` does not exist.
//   - LINES source rows of the picture, at most 1023 (10 bit row counter); two rows of the line buffer (512 words of 16 bytes) hold the row
//     being collected and the row being written.
//   - Four buffers, buffer n at fb_base + n x fb_stride (both registers of cbm2_regs.v, set by the app from desc.toml `fb_base`, `fb_stride`).
//     The buffer is written with 16-byte e_ commands; e_addr counts 16-bit units. The app blanks only the buffers that end below
//     0x02000000 (docs/upstream/core-guide.md, "The frame buffer the host reads"); keep yours below it.
//
// Everything on the sys_clk side moves only on `dotst`, so a pause (no pixel enables) stops it too. A completed line goes to the ui_clk side by a
// toggle; that side reads the word from the line buffer and writes it through the e_ port, one MIG command at a time.
`timescale 1ns / 1ps
module cbm2_pixw #(
    parameter integer COLS = 352,                   // pixels a row: a multiple of 8, 8 to 1016; the row stride is COLS x 4 bytes
    parameter integer LINES = 256
) (
    input  wire         sys_clk,
    input  wire         sys_rst,
    input  wire         dotst,
    input  wire [23:0]  rgb888,
    input  wire         hblank,
    input  wire         vblank,
    input  wire         vic_mode,
    input  wire         low_profile,
    input  wire         ntsc,
    output wire         quiet,                        // sys_clk: no line is on its way to the DDR2
    output reg          frame_tgl = 1'b0,             // toggles with every complete frame
    output reg  [7:0]   latest = 8'd0,                // b7 valid, b1:0 the buffer of the newest complete frame
    output reg  [7:0]   seq = 8'd0,
    output reg  [15:0]  overruns = 16'd0,
    // the board can read these (JTAG words 8, 9): lines handed to the ui side, commands the port took, the ui side's state
    output reg  [15:0]  lines_out = 16'd0,
    output reg  [15:0]  e_acc = 16'd0,
    output wire [15:0]  ui_dbg,
    // quasi static, from the app (cpu_clk)
    input  wire [31:0]  fb_base,                      // DDR2 byte address of buffer 0
    input  wire [31:0]  fb_stride,                    // bytes between the buffers
    // ui_clk: the host's e_ port
    input  wire         ui_clk,
    input  wire         ui_rst,
    output reg  [26:0]  e_addr = 27'd0,
    output reg  [2:0]   e_cmd = 3'd0,
    output reg          e_en = 1'b0,
    input  wire         e_rdy,
    output reg  [127:0] e_wdf_data = 128'd0,
    output wire [15:0]  e_wdf_mask,
    output wire         e_wdf_wren
);
    localparam integer WORDS = COLS / 4;
    // Compact buffers match the geometry supplied to the application scaler.
    // The VIC sync window is 382x270 PAL or 404x250 NTSC, padded to words.
    // The inherited CRTC pipeline emits nine dots per character for both
    // profiles: 80 columns need all 720 samples, including the spacing dots.
    wire [9:0] picture_cols = vic_mode ? (ntsc ? 10'd408 : 10'd384) : COLS;
    wire [9:0] source_lines = vic_mode ? (ntsc ? 10'd250 : 10'd270) : low_profile ? 10'd200 : LINES;
    wire [7:0] picture_words = picture_cols[9:2];
    // the parameter cannot lie: a COLS this writer does not lay out is an elaboration error, not a picture with the wrong stride
    generate
        if (COLS < 8 || COLS > 1016 || (COLS % 8) != 0) begin : bad_cols
            cbm2_pixw_COLS_is_not_supported cols_error ();
        end
        if (LINES < 1 || LINES > 1023) begin : bad_lines
            cbm2_pixw_LINES_is_not_supported lines_error ();
        end
    endgenerate
    // ------------------------------------------------------------------ sys_clk side
    reg         hb_d = 1'b1, vb_d = 1'b1;
    reg         in_frame = 1'b0;
    reg [9:0]   x = 10'd0;                            // dots since hblank ended
    reg [9:0]   ly = 10'h3FF;                         // lines since vblank ended
    reg         cap = 1'b0;                           // this line is in the window
    reg [9:0]   cap_row = 10'd0;
    reg [127:0] acc = 128'd0;
    reg [1:0]   pk = 2'd0;
    reg [7:0]   grp = 8'd0;
    reg         half = 1'b0;
    reg [1:0]   fcnt = 2'd0;                          // buffer of the frame that starts next
    reg [1:0]   fwb = 2'd0;                           // buffer of this frame
    (* ram_style = "block" *) reg [127:0] lb [0:511];
    reg         ln_tgl = 1'b0;
    reg [9:0]   ln_row = 10'd0;
    reg [1:0]   ln_wb = 2'd0;
    reg         ln_half = 1'b0;
    reg [7:0] ln_words=8'd0;
    reg [7:0] ln_xoff=0;
    reg [9:0] ln_pitch=0;
    reg [7:0] ln_full_words=0;
    reg ln_double=0;
    reg frame_has_line=1'b0;
    reg waiting_last = 1'b0;
    wire        ack_tgl;
    (* ASYNC_REG = "TRUE" *) reg [1:0] ack_s = 2'b00;
    assign quiet = (ack_s[1] == ln_tgl);

    // the next state of one dot, combinational
    reg         ls, fs, fe, in_n, cap_n, last_word;
    reg [9:0]   x_n, ly_n, row_n;
    reg [1:0]   pk_n;
    reg [7:0]   grp_n;
    reg         pix_cap;
    always @* begin
        ls = hb_d & ~hblank;
        fs = vb_d & ~vblank;
        fe = ~vb_d & vblank;
        in_n = (in_frame | fs) & ~fe;
        x_n = x; ly_n = ly; cap_n = cap; pk_n = pk; grp_n = grp; row_n = cap_row;
        last_word = 1'b0;
        pix_cap = 1'b0;
        if (fs) begin ly_n = 10'h3FF; cap_n = 1'b0; end
        if (fe) cap_n = 1'b0;
        if (ls) begin
            x_n = 10'd0; pk_n = 2'd0; grp_n = 8'd0;
            if (in_n && !vblank) begin
                ly_n = ly_n + 10'd1;
                cap_n = (ly_n < source_lines);
                row_n = low_profile ? (ly_n << 1) : ly_n;
            end else cap_n = 1'b0;
        end
        if (!hblank) begin
            if (cap_n && x_n < picture_cols) begin
                pix_cap = 1'b1;
                pk_n = pk_n + 2'd1;
                if (pk_n == 2'd0) begin                     // the fourth pixel of the word
                    grp_n = grp_n + 8'd1;
                    if (grp_n == picture_words) last_word = 1'b1;
                end
            end
            x_n = x_n + 10'd1;
        end
    end

    always @(posedge sys_clk) begin
        ack_s <= {ack_s[0], ack_tgl};
        if (dotst) begin
            hb_d <= hblank; vb_d <= vblank;
            if (fs) begin fwb <= fcnt; fcnt <= fcnt + 2'd1; waiting_last <= 1'b0; frame_has_line<=0; end
            if (fe && frame_has_line) waiting_last<=1;
            if (pix_cap) begin
                acc <= {8'd0,rgb888, acc[127:32]};
                if (pk_n == 2'd0) lb[{half, grp}] <= {8'd0,rgb888, acc[127:32]};
            end
            x <= x_n; ly <= ly_n; cap <= cap_n; pk <= pk_n; grp <= grp_n; cap_row <= row_n; in_frame <= in_n;
            if (last_word || (!hb_d && hblank && cap && x != 0)) begin                            // the line is complete: hand it to the ui side
                if (ack_s[1] != ln_tgl) overruns <= overruns + 16'd1;
                lines_out <= lines_out + 16'd1;
                ln_tgl <= ~ln_tgl;
                ln_row <= row_n; ln_wb <= fwb; ln_half <= half;
                ln_words <= last_word ? picture_words : grp + (pk != 0);
                ln_xoff <= 0;
                ln_pitch <= picture_cols; ln_full_words <= picture_words;
                ln_double <= low_profile;
                frame_has_line<=1;
                if (!last_word && pk != 0) lb[{half,grp}] <= acc >> ((4-pk)*32);
                half <= ~half;
                cap <= 1'b0;
            end
        end
        // frame done: the last line is written (acknowledged by the ui side)
        if (waiting_last && ack_s[1] == ln_tgl) begin
            waiting_last <= 1'b0;
            frame_tgl <= ~frame_tgl;
            latest <= {1'b1, 5'd0, fwb};
            seq <= seq + 8'd1;
        end
        if (sys_rst) begin in_frame <= 1'b0; waiting_last <= 1'b0; cap <= 1'b0; frame_has_line<=0; end
    end

    // ------------------------------------------------------------------ ui_clk side
    (* ASYNC_REG = "TRUE" *) reg [2:0] ln_s = 3'b000;
    reg         ack_r = 1'b0;
    assign ack_tgl = ack_r;
    reg [127:0] lb_q = 128'd0;
    reg [8:0]   rd_a = 9'd0;
    reg [3:0]   us = 4'd0;
    reg [7:0]   ug = 8'd0;
    reg [9:0]   u_row = 10'd0;
    reg [1:0]   u_wb = 2'd0;
    reg [7:0] u_words=0, u_xoff=0;
    reg [9:0] u_pitch=0;
    reg [7:0] u_full_words=0;
    reg u_double=0;
    reg         u_half = 1'b0;
    // the registers cross from cpu_clk: a value counts when two samples in a row agree
    reg [31:0]  b_a = 32'd0, b_b = 32'd0, b_q = 32'h01800000;
    reg [31:0]  s_a = 32'd0, s_b = 32'd0, s_q = 32'h00120000;
    reg [26:0]  buf_w = 27'd0;
    localparam U_IDLE = 4'd0, U_BASE = 4'd1, U_RD = 4'd2, U_W1 = 4'd3, U_W2 = 4'd4, U_PUT = 4'd5, U_NEXT = 4'd6;
    // 16-bit units: a row is 2*COLS units (COLS x 4 bytes, the host's stride), a word 8; the row's offset is taken in U_BASE
    reg  [26:0] row_w = 27'd0;
    wire [26:0] base_w = b_q[27:1];
    wire [26:0] stride_w = s_q[27:1];
    assign e_wdf_mask = 16'h0000;
    assign ui_dbg = {ui_rst, us, u_wb, u_half, ug};
    assign e_wdf_wren = e_en & (e_cmd == 3'b000);

    always @(posedge ui_clk) begin
        ln_s <= {ln_s[1:0], ln_tgl};
        lb_q <= lb[rd_a];
        if (e_en && e_rdy) e_acc <= e_acc + 16'd1;
        b_a <= fb_base;   b_b <= b_a;   if (b_a == b_b) b_q <= b_b;
        s_a <= fb_stride; s_b <= s_a;   if (s_a == s_b) s_q <= s_b;
        if (ui_rst) begin
            us <= U_IDLE; e_en <= 1'b0;
        end else case (us)
        U_IDLE: if (ln_s[2] != ln_s[1]) begin
            u_row <= ln_row; u_wb <= ln_wb; u_half <= ln_half; ug <= 8'd0; u_words<=ln_words; u_xoff<=ln_xoff;
            u_pitch<=ln_pitch; u_full_words<=ln_full_words; u_double<=ln_double;
            us <= U_BASE;
        end
        U_BASE: begin                                  // buffer base in 16-bit units
            // Constant shift/add pitches avoid a variable multiplier.
            case(u_pitch)
            10'd384: row_w <= ({17'd0,u_row}<<9)+({17'd0,u_row}<<8);
            10'd408: row_w <= ({17'd0,u_row}<<9)+({17'd0,u_row}<<8)+({17'd0,u_row}<<5)+({17'd0,u_row}<<4);
            10'd640: row_w <= ({17'd0,u_row}<<10)+({17'd0,u_row}<<8);
            default: row_w <= {17'd0,u_row} * (COLS*2);
            endcase
            buf_w <= base_w + (u_wb == 2'd0 ? 27'd0 : u_wb == 2'd1 ? stride_w : u_wb == 2'd2 ? {stride_w[25:0], 1'b0} : {stride_w[25:0], 1'b0} + stride_w);
            us <= U_RD;
        end
        U_RD: begin rd_a <= {u_half, (ug-u_xoff)}; us <= U_W1; end
        U_W1: us <= U_W2;
        U_W2: begin                                    // lb_q holds the word
            e_wdf_data <= ug >= u_xoff && (ug-u_xoff) < u_words ? lb_q : 128'd0;
            e_addr <= buf_w + row_w + {16'd0, ug, 3'd0};
            e_cmd <= 3'b000;
            e_en <= 1'b1;
            us <= U_PUT;
        end
        U_PUT: if (e_rdy) begin e_en <= 1'b0; us <= U_NEXT; end
        U_NEXT: begin
            if (ug == u_full_words - 1) begin
                if(u_double)begin
                    u_double<=0; u_row<=u_row+1'b1; ug<=0; us<=U_BASE;
                end else begin ack_r <= ln_s[2]; us <= U_IDLE; end
            end else begin ug <= ug + 8'd1; us <= U_RD; end
        end
        default: us <= U_IDLE;
        endcase
    end
endmodule
