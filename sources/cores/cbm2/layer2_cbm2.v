// SPDX-License-Identifier: GPL-3.0-or-later
// CBM-II business machines, full-device TRX64 core. See docs/PORT.md.
`timescale 1ns / 1ps
module layer2_cbm2 (
    input  wire IEC_ATN_I,
    input  wire IEC_CLOCK_I,
    input  wire IEC_DATA_I,
    input  wire SLOT_DMAn,
    input  wire SLOT_EXROMn,
    input  wire SLOT_GAMEn,
    input  wire SLOT_IRQn,
    input  wire SLOT_NMIn,
    input  wire SLOT_RST_I,
    input  wire adc_bclk,
    input  wire adc_lrck,
    input  wire adc_sdo,
    input  wire ap_gnt,
    input  wire app_cart_force_tgl,
    input  wire app_cart_kill_tgl,
    input  wire app_pause,
    input  wire app_stop,
    input  wire audio_sample_en,
    input  wire c2n_motor_i,
    input  wire c2n_read_i,
    input  wire c2n_sense_i,
    input  wire c2n_write_i,
    input  wire c64_freeze,
    input  wire c64_gclk,
    input  wire c64_halt_req,
    input  wire c64_restore,
    input  wire c_rd_valid,
    input  wire c_rdy,
    input  wire c_wdf_rdy,
    input  wire core_reset_req,
    input  wire cpu_clk,
    input  wire cpu_rst,
    input  wire cw_re,
    input  wire cw_we,
    input  wire dbg_re,
    input  wire dbg_trx_sel,
    input  wire dbg_we,
    input  wire ddr_calib,
    input  wire dma_bus,
    input  wire dma_req_tgl,
    input  wire dma_rom,
    input  wire dma_we,
    input  wire drv_c64_rst_n,
    input  wire drv_c64_stop,
    input  wire drv_done_tgl,
    input  wire drv_io_rd,
    input  wire drv_io_wr,
    input  wire drv_t16,
    input  wire drv_t1k,
    input  wire drv_t4,
    input  wire e_rd_valid,
    input  wire e_rdy,
    input  wire gcr_io_rd,
    input  wire gcr_io_wr,
    input  wire iec_port_off,
    input  wire iec_rst_n_cpu,
    input  wire mclk,
    input  wire mclk_rst,
    input  wire port_req,
    input  wire port_rom,
    input  wire port_we,
    input  wire pp_grant,
    input  wire pp_ready,
    input  wire px_ev_flip,
    input  wire px_ev_vsync,
    input  wire reu_cmd_ready,
    input  wire reu_rdata_valid,
    input  wire sid2x_clk,
    input  wire sidcv_we,
    input  wire smp_en,
    input  wire smp_f_done_tgl,
    input  wire snp_rack,
    input  wire snp_req,
    input  wire snp_rwn,
    input  wire stop_tgl,
    input  wire sys_clk,
    input  wire sys_rst,
    input  wire turbo_upd,
    input  wire ui_clk,
    input  wire ui_rst,
    input  wire [11:0] sidcv_addr,
    input  wire [127:0] c_rd_data,
    input  wire [127:0] drv_done_rdata,
    input  wire [15:0] dma_addr,
    input  wire [15:0] port_addr,
    input  wire [15:0] reu_rdata,
    input  wire [15:0] sid_base,
    input  wire [15:0] sid_mask,
    input  wire [16:0] cw_addr,
    input  wire [1:0] drv_halt_s,
    input  wire [1:0] mc_halt_s,
    input  wire [1:0] sid_res,
    input  wire [1:0] sid_waves,
    input  wire [1:0] vmode_sys,
    input  wire [23:0] dbg_addr,
    input  wire [23:0] drv_io_addr,
    input  wire [23:0] gcr_io_addr,
    input  wire [25:0] snp_addr,
    input  wire [2:0] sid_split,
    input  wire [31:0] dbg_wdata,
    input  wire [31:0] host_caps,
    input  wire [31:0] sid_gains,
    input  wire [31:0] sid_gains2,
    input  wire [31:0] smp_f_data,
    input  wire [31:0] snp_rdata,
    input  wire [31:0] snp_wdata,
    input  wire [31:0] usr_access,
    input  wire [3:0] paddle_cmp_i,
    input  wire [3:0] reu_s2,
    input  wire [3:0] sid_digi,
    input  wire [3:0] snp_be,
    input  wire [4:0] c64_joy1,
    input  wire [4:0] c64_joy2,
    input  wire [4:0] machine_ctl,
    input  wire [4:0] sid_lv_addr,
    input  wire [5:0] app_s2,
    input  wire [63:0] c64_keys,
    input  wire [63:0] ddr_cal,
    input  wire [7:0] SLOT_DATA,
    input  wire [7:0] bus_m_s2,
    input  wire [7:0] cart_type_s2,
    input  wire [7:0] cw_wdata,
    input  wire [7:0] dma_wdata,
    input  wire [7:0] drv_io_wdata,
    input  wire [7:0] gcr_io_wdata,
    input  wire [7:0] port_wdata,
    input  wire [7:0] px_rdata,
    input  wire [7:0] sidcv_wdata,
    input  wire [7:0] snp_dack_tag,
    input  wire [7:0] snp_rack_tag,
    input  wire [7:0] snp_tag,
    input  wire [7:0] turbo_en,
    input  wire [7:0] turbo_prefer,
    input  wire [9:0] cram_addr,
    output wire IEC_ATN_O,
    output wire IEC_CLOCK_O,
    output wire IEC_DATA_O,
    output wire SLOT_ADDRDIR,
    output wire SLOT_ADDROEn,
    output wire SLOT_BA,
    output wire SLOT_DATADIR,
    output wire SLOT_DATAOEn,
    output wire SLOT_DOTCLK,
    output wire SLOT_IO1n,
    output wire SLOT_IO2n,
    output wire SLOT_PHI2,
    output wire SLOT_ROMHn,
    output wire SLOT_ROMLn,
    output wire ap_req,
    output wire c2n_motor_en,
    output wire c2n_motor_o,
    output wire c2n_read_en,
    output wire c2n_read_o,
    output wire c2n_sense_o,
    output wire c2n_write_en,
    output wire c2n_write_o,
    output wire c64_atn_o,
    output wire c64_ce,
    output wire c64_clk_o,
    output wire c64_data_o,
    output wire c64_halted,
    output wire c_en,
    output wire c_wdf_wren,
    output wire cart_active,
    output wire cw_ack,
    output wire cw_irq,
    output wire d7ff_ev,
    output wire dbg_ev,
    output wire dbg_own,
    output wire dbg_stop,
    output wire dma_done_tgl,
    output wire drv_clk_o,
    output wire drv_data_o,
    output wire drv_io_ack,
    output wire drv_io_nc,
    output wire drv_tgl,
    output wire drv_we,
    output wire e_en,
    output wire e_wdf_wren,
    output wire gate_frz,
    output wire gcr_io_ack,
    output wire gcr_io_nc,
    output wire paddle_adj_en,
    output wire paddle_adj_o,
    output wire paddle_dis_en,
    output wire paddle_dis_o,
    output wire pp_eof,
    output wire pp_req,
    output wire pp_valid,
    output wire px_re,
    output wire px_we,
    output wire reu_cmd_valid,
    output wire reu_cmd_we,
    output wire sid_sock1_n,
    output wire sid_sock2_n,
    output wire sid_sock_addr,
    output wire slot_ahi_t,
    output wire slot_d_t,
    output wire slot_rst_o,
    output wire slot_rw,
    output wire smp_f_tgl,
    output wire trx_j_rvalid,
    output wire win_cram_use,
    output wire win_port_rom,
    output wire win_port_use,
    output wire win_port_we,
    output wire [127:0] c_wdf_data,
    output wire [127:0] e_wdf_data,
    output wire [15:0] ap_addr,
    output wire [15:0] c_wdf_mask,
    output wire [15:0] e_wdf_mask,
    output wire [15:0] reu_wdata,
    output wire [15:0] slot_a,
    output wire [15:0] tx_view,
    output wire [15:0] win_port_addr,
    output wire [1:0] reu_wdata_we,
    output wire [23:0] reu_cmd_addr,
    output wire [255:0] drive_dbg,
    output wire [25:0] drv_addr,
    output wire [26:0] c_addr,
    output wire [26:0] e_addr,
    output wire [26:0] smp_f_addr,
    output wire [2:0] c_cmd,
    output wire [2:0] drive_leds_n,
    output wire [2:0] e_cmd,
    output wire [31:0] drv_wdata,
    output wire [31:0] trx_j_rdata,
    output wire [3:0] cram_rdata,
    output wire [3:0] drv_be,
    output wire [3:0] pix_color,
    output wire [4:0] c64_leds,
    output wire [7:0] ap_wdata,
    output wire [7:0] cw_rdata,
    output wire [7:0] d7ff_data,
    output wire [7:0] dma_rdata_q,
    output wire [7:0] drv_io_rdata,
    output wire [7:0] gcr_io_rdata,
    output wire [7:0] pp_data,
    output wire [7:0] ram_rdata,
    output wire [7:0] sid_lv_data,
    output wire [7:0] slot_d_o,
    output wire [7:0] win_port_wdata,
    output wire [8:0] pix_y,
    output wire [9:0] pix_x,
    output wire [9:0] win_cram_addr,
    output wire signed [23:0] audio_l,
    output wire signed [23:0] audio_r
);

    wire [7:0] ctrl, cfg, cfg_ext, drive_ctl;
    wire ready;
    wire [1:0] mount_tgl, drive_led;
    wire led_test;
    wire [63:0] drive_sizes;
    wire halt = c64_halt_req | mc_halt_s[1] | machine_ctl[1] | ctrl[1];
    wire [23:0] rgb888;
    wire hblank,vblank,dotst,video_rst,root_clk,vic_mode,low_profile,video_ntsc,gfx_active;
    wire [31:0] frames,fb_base,fb_stride;
    wire [7:0] fb_latest,fb_seq;
    wire [15:0] fb_over;
    wire [17:0] sample;
    wire load_sel = !cw_addr[16] && cw_addr[15:6] == 10'h004;
    wire [7:0] reg_q,load_q;
    wire reg_ack,load_ack;
    assign cw_rdata=load_sel ? load_q : reg_q;
    assign cw_ack=load_sel ? load_ack : reg_ack;
    wire load_req,load_we,load_done;
    wire [23:0] load_addr;
    wire [7:0] load_data,load_result;
    wire [19:0] exec_target;
    wire exec_req,exec_done;
    wire [7:0] diag_flags;
    wire [7:0] loader_flags = {diag_flags[7],ddr_calib,diag_flags[5:0]};
    wire [31:0] diag_cpu,diag_steps;
    cbm2_loader loader(.clk(cpu_clk),.we(cw_we && load_sel),.re(cw_re && load_sel),.addr(cw_addr),.wdata(cw_wdata),
        .rdata(load_q),.ack(load_ack),.cfg(cfg),.cfg_ext(cfg_ext),.ready(ready),.drive_ctl(drive_ctl),.mount_tgl(mount_tgl),.drive_sizes(drive_sizes),
        .diag_flags(loader_flags),.drive_led(drive_led),.led_test(led_test),.diag_cpu(diag_cpu),.diag_steps(diag_steps),
        .exec_target(exec_target),.exec_req(exec_req),.exec_done(exec_done),
        .req(load_req),.req_we(load_we),.req_addr(load_addr),.req_data(load_data),.done(load_done),.done_data(load_result));
    cbm2_machine machine(.cpu_clk(cpu_clk),.cpu_rst(cpu_rst),.halt(halt),.reset_hold(ctrl[0] | core_reset_req),.ready(ready),
        .cfg(cfg),.cfg_ext(cfg_ext),.keys(c64_keys),.restore(c64_restore),.joy1(c64_joy1),.joy2(c64_joy2),.exec_target(exec_target),.exec_req(exec_req),.exec_done(exec_done),
        .diag_flags(diag_flags),.diag_cpu(diag_cpu),.diag_steps(diag_steps),.load_req(load_req),.load_we(load_we),.load_addr(load_addr),.load_data(load_data),.load_done(load_done),.load_q(load_result),
        .drive_ctl(drive_ctl),.mount_tgl(mount_tgl),.drive_sizes(drive_sizes),.halted(c64_halted),.root_clk(root_clk),.video_reset(video_rst),
        .rgb888(rgb888),.hblank(hblank),.vblank(vblank),.dotst(dotst),.vic_mode(vic_mode),.low_profile(low_profile),.video_ntsc(video_ntsc),.gfx_active(gfx_active),.frames(frames),.audio(sample),
        .ui_clk(ui_clk),.ui_rst(ui_rst),.c_addr(c_addr),.c_cmd(c_cmd),.c_en(c_en),.c_rdy(c_rdy),.c_wdf_rdy(c_wdf_rdy),
        .c_wdf_data(c_wdf_data),.c_wdf_mask(c_wdf_mask),.c_wdf_wren(c_wdf_wren),.c_rd_data(c_rd_data),.c_rd_valid(c_rd_valid),
        .drv_tgl(drv_tgl),.drv_addr(drv_addr),.drv_we(drv_we),.drv_wdata(drv_wdata),.drv_be(drv_be),.drv_done_tgl(drv_done_tgl),.drv_rdata(drv_done_rdata),.drive_led(drive_led));
    assign c64_leds = {4'd0,!video_rst};
    wire [7:0] status = {6'd0,c64_halted,ctrl[0] | !ready};
    cbm2_regs #(.ID(32'h324D4243),.GEOM_LINES(16'd400),.PIX_W(16'd720)) regs(
        .clk(cpu_clk),.we(cw_we && !load_sel),.re(cw_re && !load_sel),.addr(cw_addr),.wdata(cw_wdata),.rdata(reg_q),.ack(reg_ack),.irq(cw_irq),
        .build(usr_access),.ddr_cal(ddr_cal),.px_we(px_we),.px_re(px_re),.px_rdata(px_rdata),.ev_vsync(px_ev_vsync),.ev_flip(px_ev_flip),
        .ctrl(ctrl),.status(status),.info(frames),.fb_latest(fb_latest),.fb_seq(fb_seq),.fb_over(fb_over),.fb_base(fb_base),.fb_stride(fb_stride));
    cbm2_pixw #(.COLS(720),.LINES(400)) pixw(
        .sys_clk(root_clk),.sys_rst(video_rst),.dotst(dotst),.rgb888(rgb888),.hblank(hblank),.vblank(vblank),.vic_mode(vic_mode),.low_profile(low_profile),.ntsc(video_ntsc),
        .quiet(),.frame_tgl(),.latest(fb_latest),.seq(fb_seq),.overruns(fb_over),.lines_out(),.e_acc(),.ui_dbg(),.fb_base(fb_base),.fb_stride(fb_stride),
        .ui_clk(ui_clk),.ui_rst(ui_rst),.e_addr(e_addr),.e_cmd(e_cmd),.e_en(e_en),.e_rdy(e_rdy),.e_wdf_data(e_wdf_data),.e_wdf_mask(e_wdf_mask),.e_wdf_wren(e_wdf_wren));
    reg [17:0] aud1=0,aud2=0,aud=0;
    always @(posedge cpu_clk) begin aud1<=sample; aud2<=aud1; if(aud1==aud2) aud<=aud2; end
    assign audio_l={aud,6'b0};
    assign audio_r={aud,6'b0};
    reg da=0,ga=0;
    always @(posedge cpu_clk) begin da<=drv_io_rd | drv_io_wr; ga<=gcr_io_rd | gcr_io_wr; end
    assign drv_io_ack=da; assign gcr_io_ack=ga;
    assign drv_io_rdata=0; assign gcr_io_rdata=0; assign drv_io_nc=0; assign gcr_io_nc=0;

    // ---------------------------------------------------------------- the raster the host's scaler locks to
    // 504 dots of 4 sys_clk, 312 lines, colour 0; not tied to the picture, never stops (MultiCore's null, NES, ZX and DDT cores)
    reg [1:0] dph = 2'd0;
    reg [8:0] dx = 9'd0, dy = 9'd0;
    always @(posedge sys_clk) begin
        dph <= dph + 2'd1;
        if (dph == 2'd3) begin
            if (dx == 9'd503) begin
                dx <= 9'd0;
                dy <= (dy == 9'd311) ? 9'd0 : dy + 9'd1;
            end else dx <= dx + 9'd1;
        end
    end
    assign pix_color = 4'd0;
    assign pix_x = {1'b0, dx};
    assign pix_y = dy;

    // ---------------------------------------------------------------- a load on every clock port (MultiCore's DDT cores do the same)
    cbm2_clk_load ld_gclk (.clk(c64_gclk));
    cbm2_clk_load ld_sid2 (.clk(sid2x_clk));
    cbm2_clk_load ld_adc  (.clk(adc_bclk));

    assign c64_ce = 1'b1;               // the enable of the host's c64_gclk gate: 0 would stop that clock
    assign gate_frz = 1'b1;             // the app's C64_STOP may pause the core (top.v: app_pause = gate_frz & !machine_ctl[4])

    // ---------------------------------------------------------------- idle values (the host decoupler's, MultiCore host/top.v)
    assign IEC_ATN_O = 1'b0;
    assign IEC_CLOCK_O = 1'b0;
    assign IEC_DATA_O = 1'b0;
    assign c64_atn_o = 1'b1;
    assign c64_clk_o = 1'b1;
    assign c64_data_o = 1'b1;
    assign drv_clk_o = 1'b1;
    assign drv_data_o = 1'b1;
    assign SLOT_ADDRDIR = 1'b1;
    assign SLOT_ADDROEn = 1'b1;
    assign SLOT_BA = 1'b1;
    assign SLOT_DATADIR = 1'b1;
    assign SLOT_DATAOEn = 1'b1;
    assign SLOT_DOTCLK = 1'b0;
    assign SLOT_IO1n = 1'b1;
    assign SLOT_IO2n = 1'b1;
    assign SLOT_PHI2 = 1'b0;
    assign SLOT_ROMHn = 1'b1;
    assign SLOT_ROMLn = 1'b1;
    assign slot_a = {16{1'b1}};
    assign slot_ahi_t = 1'b1;
    assign slot_d_o = {8{1'b1}};
    assign slot_d_t = 1'b1;
    assign slot_rst_o = 1'b0;
    assign slot_rw = 1'b1;
    assign ap_addr = 16'd0;
    assign ap_req = 1'b0;
    assign ap_wdata = 8'd0;
    assign cart_active = 1'b0;
    assign cram_rdata = 4'd0;
    assign d7ff_data = 8'd0;
    assign d7ff_ev = 1'b0;
    assign dbg_ev = 1'b0;
    assign dbg_own = 1'b0;
    assign dbg_stop = 1'b0;
    assign dma_done_tgl = 1'b0;
    assign dma_rdata_q = 8'd0;
    assign drive_dbg = 256'd0;
    // Host uses bit 0 for floppy activity, not drive unit 0.
    // Stretch real drive activity to at least 100 ms for the keyboard lamp.
    (* ASYNC_REG="TRUE" *) reg [1:0] activity_s=0;
    reg [23:0] activity_hold=0;
    always @(posedge cpu_clk) begin
        activity_s <= {activity_s[0],|drive_led};
        if (activity_s[1]) activity_hold <= 24'd10000000;
        else if (activity_hold != 0) activity_hold <= activity_hold - 1;
    end
    assign drive_leds_n = {2'b11,~(activity_s[1] || activity_hold != 0 || led_test)};
    assign paddle_adj_en = 1'b0;
    assign paddle_adj_o = 1'b0;
    assign paddle_dis_en = 1'b0;
    assign paddle_dis_o = 1'b0;
    assign pp_data = 8'd0;
    assign pp_eof = 1'b0;
    assign pp_req = 1'b0;
    assign pp_valid = 1'b0;
    assign ram_rdata = 8'd0;
    assign reu_cmd_addr = 24'd0;
    assign reu_cmd_valid = 1'b0;
    assign reu_cmd_we = 1'b0;
    assign reu_wdata = 16'd0;
    assign reu_wdata_we = 2'd0;
    assign sid_lv_data = 8'd0;
    assign sid_sock1_n = 1'b1;
    assign sid_sock2_n = 1'b1;
    assign sid_sock_addr = 1'b0;
    assign smp_f_addr = 27'd0;
    assign smp_f_tgl = 1'b0;
    assign c2n_motor_en = 1'b0;
    assign c2n_motor_o = 1'b0;
    assign c2n_read_en = 1'b0;
    assign c2n_read_o = 1'b0;
    assign c2n_sense_o = 1'b0;
    assign c2n_write_en = 1'b0;
    assign c2n_write_o = 1'b0;
    assign trx_j_rdata = 32'd0;
    assign trx_j_rvalid = 1'b1;         // the JTAG read of the TRX window completes at once (the decoupler's value)
    assign tx_view = 16'd0;
    assign win_cram_addr = 10'd0;
    assign win_cram_use = 1'b0;
    assign win_port_addr = 16'd0;
    assign win_port_rom = 1'b0;
    assign win_port_use = 1'b0;
    assign win_port_wdata = 8'd0;
    assign win_port_we = 1'b0;

endmodule
