// SPDX-License-Identifier: GPL-3.0-or-later
// Indexed-color bitmap underneath the CRTC text, in the CRTC's own dot coordinates.
// Only two 384-byte line buffers are local; the 63,000-byte bitmap stays in DDR.
// Fetch the following bitmap row while displaying the current two raster lines.
module cbm2_gfx(
    input clk, input reset, input enable,
    input dotst, input hblank, input vblank,
    input [23:0] text_rgb, input text_on, input text_de, input [7:0] text_color,
    input [1:0] mod0, output wire [7:0] palette_index, input [23:0] palette_rgb,
    output reg out_dotst = 0, output reg out_hblank = 1, output reg out_vblank = 1,
    output wire [23:0] rgb,
    output reg req = 0, output reg [15:0] addr = 0,
    input done, input [127:0] data,
    output reg [15:0] underruns = 0
);
    reg de_prev = 0, vb_prev = 1, enabled_prev = 0;
    wire bitmap_enabled = enable && mod0[0];
    reg [9:0] x = 0, y = 10'h3ff;
    wire line_start = text_de && !de_prev;
    wire [9:0] draw_x = line_start ? 10'd0 : x;
    wire [9:0] draw_y = line_start ? y + 10'd1 : y;
    wire in_bitmap = text_de && draw_x < 720 && draw_y < 350;
    wire [7:0] row = draw_y[8:1];
    wire bank = draw_y[1];
    wire [8:0] byte_x = draw_x[9:1] + (bank ? 9'd8 : 9'd0);
    // Row pitch 360 is eight bytes off a 16-byte boundary on odd rows.
    // Each buffer contains 23 aligned DDR words, including that leading offset.
    // Commit each DDR burst as four 32-bit writes: the narrow RAM ports fit a
    // single RAMB18 instead of four parallel memories with 128-bit ports.
    (* ram_style = "block" *) reg [31:0] lines [0:255];
    reg [31:0] word_q = 0;
    reg [1:0] lane_q = 0;
    reg [7:0] tag0 = 0, tag1 = 0;
    reg valid0 = 0, valid1 = 0;
    wire row_ready = bank ? (valid1 && tag1 == row) : (valid0 && tag0 == row);
    reg [23:0] direct_q = 0, direct_out = 0;
    reg [7:0] text_index_q = 0;
    reg text_palette_q = 0, palette_out = 0;
    reg dot_q=0,hb_q=1,vb_q=1;
    reg use_bitmap_q = 0;
    wire [7:0] pixel = word_q[lane_q*8 +: 8];
    assign palette_index = text_palette_q ? text_index_q : pixel;
    assign rgb = palette_out ? palette_rgb : direct_out;
    wire opaque_text = text_on || text_color != 0;

    (* ASYNC_REG = "TRUE" *) reg [1:0] done_s = 0;
    reg fetching = 0, cancelled = 0, pending = 0;
    reg [7:0] pending_row = 0, fetch_row = 0;
    reg [4:0] fetch_word = 0;
    reg copying = 0;
    reg [1:0] part = 0;
    reg [127:0] burst_data = 0;
    wire [15:0] pending_base = 16'h0600 +
        ({8'd0,pending_row} << 8) + ({8'd0,pending_row} << 6) +
        ({8'd0,pending_row} << 5) + ({8'd0,pending_row} << 3);

    always @(posedge clk) begin
        done_s <= {done_s[0],done};
        enabled_prev <= bitmap_enabled && !reset;
        // Line-buffer/index stage, followed by synchronous RGB palette lookup.
        // Carry the complete raster and foreground/background selection through
        // both stages. Background INDEX zero is transparent even if entry 0
        // contains a visible color; foreground index zero remains opaque.
        dot_q <= dotst && !reset; hb_q <= hblank; vb_q <= vblank;
        out_dotst <= dot_q && !reset; out_hblank <= hb_q; out_vblank <= vb_q;
        word_q <= lines[{bank,byte_x[8:2]}]; lane_q <= byte_x[1:0];
        text_index_q <= text_color;
        text_palette_q <= enable && !reset && text_de && opaque_text && mod0[1];
        use_bitmap_q <= enable && !reset && mod0[0] && in_bitmap && !opaque_text && row_ready;
        direct_q <= enable && text_de && !opaque_text ? 24'd0 : text_rgb;
        direct_out <= direct_q;
        palette_out <= text_palette_q || use_bitmap_q;

        if (fetching && !copying && done_s[1] == req) begin
            burst_data <= data; part <= 0; copying <= 1;
        end
        if (copying) begin
            lines[{fetch_row[0],fetch_word,part}] <= burst_data[part*32 +: 32];
            part <= part + 1'b1;
            if (part == 3) begin
                copying <= 0;
                if (fetch_word == 22) begin
                    fetching <= 0;
                    if (!cancelled && enable && !reset) begin
                        if (fetch_row[0]) begin tag1 <= fetch_row; valid1 <= 1; end
                        else begin tag0 <= fetch_row; valid0 <= 1; end
                    end
                end else begin
                    fetch_word <= fetch_word + 1'b1;
                    addr <= addr + 16'd16;
                    req <= ~req;
                end
            end
        end
        if (!fetching && pending && bitmap_enabled && !reset) begin
            pending <= 0;
            fetch_row <= pending_row; fetch_word <= 0;
            addr <= {pending_base[15:4],4'b0};
            req <= ~req; fetching <= 1; cancelled <= 0;
            if (pending_row[0]) valid1 <= 0; else valid0 <= 0;
        end
        if (dotst) begin
            de_prev <= text_de; vb_prev <= vblank;
            if (vblank) begin y <= 10'h3ff; x <= 0; end
            else if (text_de) begin
                x <= draw_x + 1'b1;
                if (line_start) begin
                    y <= draw_y;
                    if (bitmap_enabled && draw_y < 350 && !row_ready) underruns <= underruns + 1'b1;
                    if (bitmap_enabled && !draw_y[0] && draw_y < 348) begin
                        pending <= 1; pending_row <= row + 1'b1;
                    end
                end
            end
            if (bitmap_enabled && vblank && !vb_prev) begin pending <= 1; pending_row <= 0; end
        end
        if (bitmap_enabled && !enabled_prev && !reset) begin pending <= 1; pending_row <= 0; end
        if (reset || !enable) begin
            de_prev <= 0; vb_prev <= 1; x <= 0; y <= 10'h3ff;
        end
        if (reset || !bitmap_enabled) begin
            valid0 <= 0; valid1 <= 0; pending <= 0;
            // Finish a DDR request already in flight, but discard its row.
            cancelled <= 1;
            if (reset) underruns <= 0;
        end
    end
endmodule
