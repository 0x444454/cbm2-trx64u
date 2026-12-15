// SPDX-License-Identifier: GPL-3.0-or-later
// Guest RAM: DDR2 byte 0x01000000 + 20-bit CBM address. One cached 16-byte line.
// ROM: MiSTer boot0/boot1/boot2 layout (0xB000 bytes), loaded explicitly by the app.
// Cartridge: separate 8 KiB read-only guest aperture, loader at 0x112000.
// Segment 15: 2 KiB system RAM + 2 KiB video RAM in BRAM, so video never waits
// for DDR. Optional 4 KiB B-series Cxxx expansion is in two additional BRAMs.
// Loader addresses 000000..0EFFFF use the same DDR bridge as the guest CPU;
// system RAM, screen RAM and ROM retain their separate BRAM apertures.
// Payloads remain stable throughout each toggle handshake. Soft guest resets
// invalidate the cache but never abandon a DDR transaction already in flight.
module cbm2_memory(
    input root_clk, input reset_hold,
    input gfx_en,
    input [7:0] palette_index, output reg [23:0] palette_rgb = 0,
    output reg [1:0] gfx_mod0 = 0,
    // Independent raster reads of bank 0. The toggle and address remain held
    // until gfx_done returns; CPU/loader transactions keep their own handshake.
    input gfx_req, input [15:0] gfx_addr,
    output reg gfx_done = 0, output reg [127:0] gfx_data = 0,
    input guest_ce, input guest_we, input [24:0] guest_addr,
    input [7:0] guest_wdata, output wire [7:0] guest_rdata,
    output reg busy = 0,
    input [13:0] chr_addr, output reg [7:0] chr_data = 0,
    input [1:0] ramc_mode, input ramc_reset, output wire ramc_init_busy,
    input [10:0] color_addr, output reg [7:0] color_fg=0, output reg [7:0] color_bg=0,
    input load_req, input load_we, input [23:0] load_addr,
    input [7:0] load_data, output reg load_done = 0,
    output reg [7:0] load_q = 0,
    output reg drive_rom_wr = 0, output reg drive_rom_sel = 0,
    output reg [14:0] drive_rom_addr = 0, output reg [7:0] drive_rom_data = 0,
    input ui_clk, input ui_rst,
    output reg [26:0] c_addr = 0, output reg [2:0] c_cmd = 0,
    output reg c_en = 0, input c_rdy, input c_wdf_rdy,
    output reg [127:0] c_wdf_data = 0, output reg [15:0] c_wdf_mask = 16'hFFFF,
    output wire c_wdf_wren, input [127:0] c_rd_data, input c_rd_valid
);
    (* ram_style = "block" *) reg [7:0] rom [0:45055];
    (* ram_style = "block" *) reg [7:0] chars [0:4095];
    (* ram_style = "block" *) reg [7:0] local_ram [0:4095];
    (* ram_style = "block" *) reg [7:0] cart [0:8191];
    reg [7:0] cart_q = 0, load_cart_q = 0;
    wire cart_sel = guest_addr[24:13] == {9'h103,3'b001};
    reg [7:0] rom_q = 0, local_q = 0, ddr_q = 0;
    wire local_sel = !guest_addr[24] && guest_addr[19:16] == 4'hF;
    wire [11:0] local_addr = {guest_addr[15], guest_addr[10:0]};
    wire ramc_enabled = ramc_mode == 1 || ramc_mode == 2;
    wire guest_ramc_sel = local_sel && guest_addr[15:12] == 4'hC;
    wire [7:0] ramc_cpu_q;
    wire guest_gfx_reg = gfx_en && guest_addr[24:16] == 0 &&
        guest_addr[15:0] >= 16'h0200 && guest_addr[15:0] < 16'h0300;
    wire guest_palette = gfx_en && guest_addr[24:16] == 0 &&
        guest_addr[15:0] >= 16'h0300 && guest_addr[15:0] < 16'h0600;
    wire guest_gfx_local = guest_gfx_reg || guest_palette;
    wire [7:0] palette_cpu_q;
    assign guest_rdata = guest_gfx_reg ? (guest_addr[15:0] == 16'h0201 ? {6'd0,gfx_mod0} : 8'h00) :
        guest_palette ? palette_cpu_q : guest_addr[24] ? (cart_sel ? cart_q : rom_q) :
        guest_ramc_sel ? (ramc_enabled ? ramc_cpu_q : 8'hFF) : local_sel ? local_q : ddr_q;
    reg ce_prev = 0;
    wire request = guest_ce && !ce_prev && !reset_hold;
    (* ASYNC_REG = "TRUE" *) reg [1:0] load_s = 0;
    reg load_seen = 0;
    reg [1:0] ls = 0;
    reg [23:0] la = 0;
    reg lw = 0;
    reg [7:0] ld = 0;
    reg [7:0] load_rom_q = 0, load_ram_q = 0;
    wire load_cart_sel = la[23:13] == 11'h089; // 0x112000..0x113fff
    wire load_rom_sel = la[23:16] == 8'h10;
    wire load_local_sel = la[23:16] == 8'h0F &&
        (la[15:0] < 16'h0800 || (la[15:0] >= 16'hD000 && la[15:0] < 16'hD800));
    wire load_gfx_reg = gfx_en && la[23:16] == 0 && la[15:0] >= 16'h0200 && la[15:0] < 16'h0300;
    wire load_palette = gfx_en && la[23:16] == 0 && la[15:0] >= 16'h0300 && la[15:0] < 16'h0600;
    wire load_ddr_sel = la[23:20] == 0 && la[19:16] != 4'hF && !load_gfx_reg && !load_palette;
    wire load_rom_we = ls == 1 && lw && load_rom_sel && la[15:0] < 16'hB000;
    wire load_ram_we = ls == 1 && lw && load_local_sel;
    wire load_ramc_sel = la[23:12] == 12'h0FC && ramc_enabled;
    wire [11:0] load_local_addr = {la[15], la[10:0]};
    // Two physical write/read ports per memory, synchronous read on both.
    always @(posedge root_clk) begin
        cart_q <= cart[guest_addr[12:0]];
        rom_q <= guest_addr[15:0] < 16'hB000 ? rom[guest_addr[15:0]] : 8'hFF;
        local_q <= local_ram[local_addr];
        if (request && guest_we && local_sel && !guest_ramc_sel) local_ram[local_addr] <= guest_wdata;
        chr_data <= chars[chr_addr[11:0]];
    end
    always @(posedge root_clk) begin
        load_cart_q <= cart[la[12:0]];
        if (ls == 1 && lw && load_cart_sel) cart[la[12:0]] <= ld;
        load_rom_q <= la[15:0] < 16'hB000 ? rom[la[15:0]] : 8'hFF;
        load_ram_q <= local_ram[load_local_addr];
        if (load_rom_we) rom[la[15:0]] <= ld;
        if (load_rom_we && la[15:12] == 4'hA) chars[la[11:0]] <= ld;
        if (load_ram_we) local_ram[load_local_addr] <= ld;
    end
    // One synchronous read/write port per plane, shared by CPU, mailbox and
    // reset sweep; the other port reads the CRTC MA in parallel. No reset
    // on the array itself, to preserve BRAM inference.
    (* ram_style = "block" *) reg [7:0] fg_ram [0:2047];
    (* ram_style = "block" *) reg [7:0] bg_ram [0:2047];
    reg [7:0] fg_q=0, bg_q=0;
    reg clear_active=1, reset_prev=0;
    reg [1:0] clear_mode=0;
    reg [10:0] clear_addr=0;
    wire restart_clear = (ramc_reset && !reset_prev) || (ramc_mode != clear_mode);
    assign ramc_init_busy = clear_active || restart_clear || palette_clear || palette_restart;
    always @(posedge root_clk) begin
        reset_prev <= ramc_reset;
        if (restart_clear) begin
            clear_active <= 1; clear_addr <= 0; clear_mode <= ramc_mode;
        end else if (clear_active) begin
            clear_addr <= clear_addr + 1'b1;
            if (&clear_addr) clear_active <= 0;
        end
    end
    wire ramc_load_port = (ls == 1 || ls == 2) && load_ramc_sel;
    wire [10:0] ramc_a = clear_active ? clear_addr : ramc_load_port ? la[10:0] : guest_addr[10:0];
    wire ramc_plane = ramc_load_port ? la[11] : guest_addr[11];
    wire ramc_write = !restart_clear && (clear_active ||
        (ramc_load_port ? (ls == 1 && lw) : (request && guest_we && guest_ramc_sel && ramc_enabled)));
    wire [7:0] ramc_d = ramc_load_port ? ld : guest_wdata;
    always @(posedge root_clk) begin
        fg_q <= fg_ram[ramc_a];
        bg_q <= bg_ram[ramc_a];
        if (ramc_write && (clear_active || !ramc_plane))
            fg_ram[ramc_a] <= clear_active ? 8'hFF : ramc_d;
        if (ramc_write && (clear_active || ramc_plane))
            bg_ram[ramc_a] <= clear_active ? (clear_mode == 2 ? 8'h00 : 8'hFF) : ramc_d;
        color_fg <= fg_ram[color_addr];
        color_bg <= bg_ram[color_addr];
    end
    assign ramc_cpu_q = guest_addr[11] ? bg_q : fg_q;
    // Three byte-write planes, each with one CPU/loader port and one lookup
    // port. All RGB components are fetched in parallel on the same clock.
    (* ram_style = "block" *) reg [7:0] palette_r [0:255];
    (* ram_style = "block" *) reg [7:0] palette_g [0:255];
    (* ram_style = "block" *) reg [7:0] palette_b [0:255];
    reg [7:0] pr_q=0,pg_q=0,pb_q=0;
    reg palette_clear=1,palette_reset_prev=0;
    reg [7:0] palette_clear_addr=0;
    wire palette_restart = ramc_reset && !palette_reset_prev;
    wire palette_load_port = (ls == 1 || ls == 2) && load_palette;
    wire [7:0] palette_addr = palette_clear ? palette_clear_addr : palette_load_port ? la[7:0] : guest_addr[7:0];
    wire [3:0] palette_plane = palette_load_port ? la[11:8] : guest_addr[11:8];
    wire palette_write = !palette_restart && (palette_clear ||
        (palette_load_port ? ls == 1 && lw : request && guest_we && guest_palette));
    wire [7:0] palette_d = palette_load_port ? ld : guest_wdata;
    assign palette_cpu_q = guest_addr[11:8] == 3 ? pr_q : guest_addr[11:8] == 4 ? pg_q : pb_q;
    always @(posedge root_clk) begin
        palette_reset_prev <= ramc_reset;
        if (palette_restart) begin palette_clear <= 1; palette_clear_addr <= 0; end
        else if (palette_clear) begin
            palette_clear_addr <= palette_clear_addr + 1'b1;
            if (&palette_clear_addr) palette_clear <= 0;
        end
        pr_q <= palette_r[palette_addr]; pg_q <= palette_g[palette_addr]; pb_q <= palette_b[palette_addr];
        if (palette_write && (palette_clear || palette_plane == 3))
            palette_r[palette_addr] <= palette_clear ? {palette_clear_addr[7:5],palette_clear_addr[7:5],palette_clear_addr[7:6]} : palette_d;
        if (palette_write && (palette_clear || palette_plane == 4))
            palette_g[palette_addr] <= palette_clear ? {palette_clear_addr[4:2],palette_clear_addr[4:2],palette_clear_addr[4:3]} : palette_d;
        if (palette_write && (palette_clear || palette_plane == 5))
            palette_b[palette_addr] <= palette_clear ? {4{palette_clear_addr[1:0]}} : palette_d;
        if (ramc_reset) gfx_mod0 <= 0;
        else if (ls == 1 && lw && load_gfx_reg && la[15:0] == 16'h0201) gfx_mod0 <= ld[1:0];
        else if (request && guest_we && guest_gfx_reg && guest_addr[15:0] == 16'h0201) gfx_mod0 <= guest_wdata[1:0];
    end
    always @(posedge root_clk) begin
        palette_rgb <= {palette_r[palette_index],palette_g[palette_index],palette_b[palette_index]};
    end
    reg req_tgl = 0, rsp_tgl = 0;
    reg [19:0] req_addr = 0;
    reg req_we = 0;
    // Pixels stay in guest DDR. The raster fetches short bursts into two line
    // buffers; it never writes the host display buffers behind the frame writer.
    reg owner_load = 0;
    reg [7:0] req_data = 0;
    reg [127:0] rsp_data = 0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] rsp_s = 0;
    reg cache_valid = 0;
    reg [15:0] cache_tag = 0;
    reg [127:0] cache_line = 0;
    always @(posedge root_clk) begin
        load_s <= {load_s[0], load_req};
        ce_prev <= guest_ce;
        rsp_s <= {rsp_s[0], rsp_tgl};
        drive_rom_wr <= 0;
        if (ls == 0 && !busy && !ramc_init_busy && load_s[1] != load_seen) begin
            cache_valid <= 0;
            load_seen <= load_s[1]; la <= load_addr; lw <= load_we; ld <= load_data; ls <= 1;
        end else if (ls == 1) begin
            if (la[23:16] == 8'h12 && lw) begin
                drive_rom_sel <= la[15]; drive_rom_addr <= la[14:0];
                drive_rom_data <= ld; drive_rom_wr <= 1;
            end
            if (load_ddr_sel) begin
                // A new CPU request has priority; retain the loader mailbox
                // until the DDR bridge is idle. ROM/BRAM uploads do not need DDR.
                if (!busy && !(request && !guest_addr[24] && !local_sel && !guest_gfx_local)) begin
                    req_addr <= la[19:0]; req_data <= ld; req_we <= lw;
                    req_tgl <= ~req_tgl; busy <= 1; owner_load <= 1; ls <= 3;
                end
            end else ls <= 2;
        end else if (ls == 2) begin
            load_q <= load_gfx_reg ? (la[15:0] == 16'h0201 ? {6'd0,gfx_mod0} : 8'h00) :
                load_palette ? (la[11:8] == 3 ? pr_q : la[11:8] == 4 ? pg_q : pb_q) : load_cart_sel ? load_cart_q : load_rom_sel ? load_rom_q : load_local_sel ? load_ram_q : load_ramc_sel ? (la[11] ? bg_q : fg_q) : 8'hFF;
            load_done <= load_seen; ls <= 0;
        end
        if (request && !busy && !guest_addr[24] && !local_sel && !guest_gfx_local) begin
            if (!guest_we && cache_valid && cache_tag == guest_addr[19:4])
                ddr_q <= cache_line[8*guest_addr[3:0] +: 8];
            else begin
                req_addr <= guest_addr[19:0]; req_data <= guest_wdata; req_we <= guest_we;
                req_tgl <= ~req_tgl; busy <= 1; owner_load <= 0;
                if (guest_we) cache_valid <= 0;
            end
        end
        if (busy && rsp_s[1] == req_tgl) begin
            busy <= 0;
            if (owner_load) begin
                load_q <= req_we ? req_data : rsp_data[8*req_addr[3:0] +: 8];
                load_done <= load_seen; ls <= 0; cache_valid <= 0;
            end else if (!req_we) begin
                cache_line <= rsp_data; cache_tag <= req_addr[19:4]; cache_valid <= 1;
                ddr_q <= rsp_data[8*req_addr[3:0] +: 8];
            end
        end
        if (reset_hold) cache_valid <= 0;
    end
    (* ASYNC_REG = "TRUE" *) reg [1:0] rq_s = 0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] gfx_s = 0;
    reg gfx_seen = 0;
    reg rq_seen = 0;
    reg [2:0] us = 0;
    assign c_wdf_wren = c_en && c_cmd == 0;
    always @(posedge ui_clk) begin
        rq_s <= {rq_s[0], req_tgl};
        gfx_s <= {gfx_s[0], gfx_req};
        if (ui_rst) begin c_en <= 0; us <= 0; rq_seen <= rsp_tgl; gfx_seen <= gfx_done; end
        else case (us)
        0: if (rq_s[1] != rq_seen) begin
            rq_seen <= rq_s[1];
            c_addr <= 27'h0800000 + {8'd0, req_addr[19:4], 3'd0};
            c_cmd <= req_we ? 3'd0 : 3'd1;
            c_wdf_data <= {16{req_data}};
            c_wdf_mask <= ~(16'h0001 << req_addr[3:0]);
            c_en <= 1; us <= 1;
        end else if (gfx_s[1] != gfx_seen) begin
            gfx_seen <= gfx_s[1];
            c_addr <= 27'h0800000 + {12'd0,gfx_addr[15:4],3'd0};
            c_cmd <= 3'd1; c_en <= 1; us <= 3;
        end
        1: if (c_rdy && (c_cmd != 0 || c_wdf_rdy)) begin
            c_en <= 0;
            if (c_cmd == 0) begin rsp_tgl <= rq_seen; us <= 0; end
            else if (c_rd_valid) begin rsp_data <= c_rd_data; rsp_tgl <= rq_seen; us <= 0; end
            else us <= 2;
        end
        2: if (c_rd_valid) begin rsp_data <= c_rd_data; rsp_tgl <= rq_seen; us <= 0; end
        3: if (c_rdy) begin
            c_en <= 0;
            if (c_rd_valid) begin gfx_data <= c_rd_data; gfx_done <= gfx_seen; us <= 0; end
            else us <= 4;
        end
        4: if (c_rd_valid) begin gfx_data <= c_rd_data; gfx_done <= gfx_seen; us <= 0; end
        default: us <= 0;
        endcase
    end
endmodule
