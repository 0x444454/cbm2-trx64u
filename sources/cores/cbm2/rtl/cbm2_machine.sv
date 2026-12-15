// SPDX-License-Identifier: GPL-3.0-or-later
import cbm2_types::*;
module cbm2_machine(
    input cpu_clk, input cpu_rst, input halt, input reset_hold, input ready,
    input [7:0] cfg, cfg_ext, input [63:0] keys, input restore, input [4:0] joy1, joy2,
    input [19:0] exec_target, input exec_req, output reg exec_done = 0,
    output [7:0] diag_flags, output [31:0] diag_cpu, output [31:0] diag_steps,
    input load_req, input load_we, input [23:0] load_addr, input [7:0] load_data,
    output load_done, output [7:0] load_q,
    input [7:0] drive_ctl, input [1:0] mount_tgl, input [63:0] drive_sizes,
    output wire halted, output wire root_clk, output wire video_reset,
    output [23:0] rgb888, output hblank, output vblank, output dotst, output vic_mode,
    output low_profile, output video_ntsc, output gfx_active,
    output reg [31:0] frames = 0, output [17:0] audio,
    input ui_clk, input ui_rst,
    output [26:0] c_addr, output [2:0] c_cmd, output c_en, input c_rdy, input c_wdf_rdy,
    output [127:0] c_wdf_data, output [15:0] c_wdf_mask, output c_wdf_wren,
    input [127:0] c_rd_data, input c_rd_valid,
    output drv_tgl, output [25:0] drv_addr, output drv_we, output [31:0] drv_wdata,
    output [3:0] drv_be, input drv_done_tgl, input [127:0] drv_rdata,
    output [1:0] drive_led
);
    wire guest_clk, locked, busy;
    (* ASYNC_REG="TRUE" *) reg [1:0] hs=0, rs=3, ready_s=0;
    reg [7:0] cfg1=1,cfg2=1;
    reg [7:0] ext1=0,ext2=0;
    wire ramc_init_busy;
    (* ASYNC_REG="TRUE" *) reg [1:0] exec_s=0;
    wire debug_taken;
    wire reset_base = rs[1] || !ready_s[1] || !locked;
    wire reset_guest = reset_base || ramc_init_busy;
    wire p500 = cfg2[4];
    wire [1:0] ramc_mode = gfx_active ? 2'd2 : (p500 || ext2[3:2] == 2'd3) ? 2'd0 : ext2[3:2];
    assign gfx_active = !p500 && cfg2[0] && ext2[4];
    assign vic_mode = p500;
    assign low_profile = !p500 && !cfg2[0];
    assign video_ntsc = cfg2[2];
    wire [31:0] guest_hz = !p500 ? 32'd36000000 : cfg2[2] ? 32'd32727266 : 32'd31527954;
    // Keep the drive and DDR mailbox clocks at 36 MHz. Skip guest pulses
    // to obtain the P500 nominal average clock without another MMCM.
    reg [25:0] rate_acc=0;
    wire [26:0] rate_sum = {1'b0,rate_acc} + {1'b0,guest_hz[25:0]};
    wire rate_tick = !p500 || reset_guest || rate_sum >= 27'd36000000;
    wire run_guest = !busy && (reset_guest || !hs[1]);
    wire step_guest = run_guest && rate_tick;
    always @(posedge root_clk) begin
        if (!p500 || reset_guest) rate_acc <= 0;
        else if (rate_sum >= 27'd36000000) rate_acc <= rate_sum - 27'd36000000;
        else rate_acc <= rate_sum[25:0];
    end
    (* ASYNC_REG="TRUE" *) reg [4:0] j1a=0,j1b=0,j2a=0,j2b=0;
    always @(posedge root_clk) begin j1a<=joy1; j1b<=j1a; j2a<=joy2; j2b<=j2a; end
    // Config bit 7 selects the P500 port mapping, not a joystick enable.
    wire [4:0] joy_port1 = cfg2[7] ? j2b : j1b;
    wire [4:0] joy_port2 = cfg2[7] ? j1b : j2b;
    reg [9:0] color_clear_addr=0;
    reg color_clear_done=0;
    always @(posedge guest_clk) begin
        if (!cfg2[6]) begin color_clear_addr<=0; color_clear_done<=0; end
        else if (!color_clear_done) begin
            color_clear_addr<=color_clear_addr+1;
            if (&color_clear_addr) color_clear_done<=1;
        end
    end
    // Stable target is held by the app until the completion toggle returns.
    wire debug_jump = exec_s[1] != exec_done && !reset_guest;
    assign diag_flags = {2'd0,hs[1],busy,reset_guest,locked,ready_s[1],halted};
    always @(posedge guest_clk) begin
        exec_s <= {exec_s[0],exec_req};
        if (reset_guest || debug_taken) exec_done <= exec_s[1];
    end
    reg halted_r=0;
    assign halted = halted_r | (halt && !locked);
    always @(posedge root_clk) begin
        hs <= {hs[0],halt}; rs <= {rs[0],reset_hold | cpu_rst}; ready_s <= {ready_s[0],ready};
        cfg1<=cfg; ext1<=cfg_ext;
        if (reset_guest) ext2<=ext1;
        if (reset_guest) cfg2[4:0]<=cfg1[4:0];
        cfg2[7:5]<=cfg1[7:5];
        // A stalled guest is already stopped: allow diagnostics even on DDR failure.
        halted_r <= hs[1] && (reset_guest || !run_guest);
    end
    cbm2_clock clocks(.cpu_clk(cpu_clk),.rst(cpu_rst),.run(step_guest),
        .root_clk(root_clk),.guest_clk(guest_clk),.locked(locked));
    wire [24:0] ma;
    wire [7:0] md,mq;
    wire mce,mwe;
    wire [13:0] ca;
    wire [7:0] cq;
    wire [10:0] color_addr;
    wire [7:0] color_fg, color_bg;
    wire gfx_req, gfx_done;
    wire [1:0] gfx_mod0; wire [7:0] palette_index; wire [23:0] palette_rgb;
    wire [15:0] gfx_addr;
    wire [127:0] gfx_data;
    wire drive_rom_wr,drive_rom_sel;
    wire [14:0] drive_rom_addr;
    wire [7:0] drive_rom_data;
    cbm2_memory memory(.root_clk(root_clk),.reset_hold(reset_guest),
        .guest_ce(mce),.guest_we(mwe),.guest_addr(ma),.guest_wdata(md),.guest_rdata(mq),.busy(busy),
        .chr_addr(ca),.chr_data(cq),.gfx_en(gfx_active),
        .palette_index(palette_index),.palette_rgb(palette_rgb),.gfx_mod0(gfx_mod0),
        .gfx_req(gfx_req),.gfx_addr(gfx_addr),.gfx_done(gfx_done),.gfx_data(gfx_data),
        .ramc_mode(ramc_mode),.ramc_reset(reset_base),.ramc_init_busy(ramc_init_busy),
        .color_addr(color_addr),.color_fg(color_fg),.color_bg(color_bg),.load_req(load_req),.load_we(load_we),.load_addr(load_addr),
        .load_data(load_data),.load_done(load_done),.load_q(load_q),
        .drive_rom_wr(drive_rom_wr),.drive_rom_sel(drive_rom_sel),.drive_rom_addr(drive_rom_addr),.drive_rom_data(drive_rom_data),
        .ui_clk(ui_clk),.ui_rst(ui_rst),.c_addr(c_addr),.c_cmd(c_cmd),.c_en(c_en),.c_rdy(c_rdy),.c_wdf_rdy(c_wdf_rdy),
        .c_wdf_data(c_wdf_data),.c_wdf_mask(c_wdf_mask),.c_wdf_wren(c_wdf_wren),.c_rd_data(c_rd_data),.c_rd_valid(c_rd_valid));
    wire [10:0] ps2;
    cbm2_keys keyboard(.clk(guest_clk),.reset(reset_guest),.keys(keys),.restore(restore),.ps2_key(ps2));
    st_ieee_bus bi,bo;
    wire [7:0] r,g,b;
    wire text_on, text_de; wire [7:0] text_color;
    wire raw_hb,raw_vb,hsync,vsync;
    cbm2_main machine(
        .trx_chr_addr(ca),.trx_chr_data(cq),
        .trx_text_on(text_on),.trx_text_de(text_de),.trx_text_color(text_color),
        .gfx_en(gfx_active),.ramc_mode(ramc_mode),.trx_color_addr(color_addr),.trx_color_fg(color_fg),.trx_color_bg(color_bg),
        .debug_jump(debug_jump),.debug_target(exec_target),.debug_taken(debug_taken),
        .debug_cpu(diag_cpu),.debug_steps(diag_steps),
        .model(!p500),.profile(cfg2[0]),.ntsc(cfg2[2]),.newVic(1'b1),.cpu2MHz(!p500 && !cfg2[3]),
        .ramSize(ext2[1:0]),.copro(2'd0),.extbankrom({2'b0,cfg2[5]}),.extbankram(4'd0),
        .pause(1'b0),.pause_out(),.CLK(guest_hz),.clk_sys(guest_clk),.reset_n(!reset_guest),
        .ps2_key(ps2),.kbd_reset(reset_guest),.joy_en(p500 || gfx_active),
        .joya({joy_port1[4],joy_port1[0],joy_port1[1],joy_port1[2],joy_port1[3]}),
        .joyb({joy_port2[4],joy_port2[0],joy_port2[1],joy_port2[2],joy_port2[3]}),
        .pot1(8'hFF),.pot2(8'hFF),.pot3(8'hFF),.pot4(8'hFF),
        .sid_cfg(2'd0),.sid_fc_off(13'd0),.sid_ld_clk(guest_clk),.sid_ld_addr(12'd0),.sid_ld_data(16'd0),.sid_ld_wr(1'b0),
        .ieee_i(bi),.ieee_o(bo),.iec_atn_o(),.iec_clk_o(),.iec_data_o(),.iec_clk_i(1'b1),.iec_data_i(1'b1),
        .ramAddr(ma),.ramData(mq),.ramOut(md),.ramCE(mce),.ramWE(mwe),.refresh(),.io_cycle(),
        .hsync(hsync),.vsync(vsync),.hblank(raw_hb),.vblank(raw_vb),.r(r),.g(g),.b(b),.audio(audio),.sftlk_sense(),
        .erase_colram(p500 && reset_guest && cfg2[6] && !color_clear_done),.erase_colram_addr(color_clear_addr),.chrgen_wr(1'b0),.chrgen_addr(14'd0),.chrgen_data(8'd0));
    wire rom_enable = drive_rom_wr;
    cbm2_ieee drives(
        .sys_clk(root_clk),.cpu_clk(cpu_clk),.rst(reset_guest),
        .p_data_o(bo.data),.p_atn_o(bo.atn),.p_ndac_o(bo.ndac),.p_nrfd_o(bo.nrfd),.p_dav_o(bo.dav),.p_eoi_o(bo.eoi),
        .p_srq_o(bo.srq),.p_ren_o(bo.ren),.p_ifc_o(bo.ifc),
        .p_data_i(bi.data),.p_atn_i(bi.atn),.p_ndac_i(bi.ndac),.p_nrfd_i(bi.nrfd),.p_dav_i(bi.dav),.p_eoi_i(bi.eoi),
        .p_srq_i(bi.srq),.p_ren_i(bi.ren),.p_ifc_i(bi.ifc),
        .r_en(drive_ctl[0]),.r_4040(drive_ctl[1]),.r_size0(drive_sizes[31:0]),.r_size1(drive_sizes[63:32]),
        .r_ro(2'b11),.r_mnt_tgl(mount_tgl),.r_base0(32'h01400000),.r_base1(32'h01600000),.r_clr_dirty_tgl(2'd0),
        .s_dirty(),.s_led(drive_led),.s_led_err(),.ev_tgl(),.ev_chunk(),.ev_unit(),
        .rom_wr(rom_enable),.rom_sel(drive_rom_sel),.rom_addr(drive_rom_addr),.rom_data(drive_rom_data),
        .drv_tgl(drv_tgl),.drv_addr(drv_addr),.drv_we(drv_we),.drv_wdata(drv_wdata),.drv_be(drv_be),
        .drv_done_tgl(drv_done_tgl),.drv_rdata(drv_rdata));
    wire dummy_hs,dummy_vs, crtc_hb,crtc_vb,vic_hb,vic_vb;
    video_sync_crtc align_video(.clk(guest_clk),.reset(reset_guest),.hsync(hsync),.vsync(vsync),
        .hblank(raw_hb),.vblank(raw_vb),.hsync_out(dummy_hs),.vsync_out(dummy_vs),.hblank_out(crtc_hb),.vblank_out(crtc_vb));
    video_sync_vic align_vic(.clk32(guest_clk),.reset(reset_guest | !p500),.pause(1'b0),
        .hsync(hsync),.vsync(vsync),.ntsc(cfg2[2]),.ntscOld(1'b0),.wide(1'b0),
        .hsync_out(),.vsync_out(),.hblank(vic_hb),.vblank(vic_vb));
    wire raster_hb = p500 ? vic_hb : crtc_hb;
    wire raster_vb = p500 ? vic_vb : crtc_vb;
    reg [1:0] pixel_phase=0; reg vb_prev=1;
    wire sample_pixel = p500 ? (&pixel_phase) : pixel_phase[0];
    always @(posedge root_clk) begin
        if(step_guest) begin
            pixel_phase<=pixel_phase+1'b1;
            if(sample_pixel) begin
                vb_prev<=raster_vb;
                if(vb_prev && !raster_vb) frames<=frames+1;
            end
        end
        if(reset_guest) begin pixel_phase<=0; vb_prev<=1; frames<=0; end
    end
    cbm2_gfx graphics(.clk(root_clk),.reset(reset_guest),.enable(gfx_active),
        .dotst(step_guest && sample_pixel && !reset_guest),.hblank(raster_hb),.vblank(raster_vb),
        .text_rgb({r,g,b}),.text_on(text_on),.text_de(text_de),.text_color(text_color),
        .mod0(gfx_mod0),.palette_index(palette_index),.palette_rgb(palette_rgb),
        .out_dotst(dotst),.out_hblank(hblank),.out_vblank(vblank),.rgb(rgb888),
        .req(gfx_req),.addr(gfx_addr),.done(gfx_done),.data(gfx_data),.underruns());
    assign video_reset = reset_guest;
endmodule
