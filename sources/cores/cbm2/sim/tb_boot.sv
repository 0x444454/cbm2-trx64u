`timescale 1ns/1ps
module tb_boot;
 reg cpu_clk=0,ui_clk=0;always #5 cpu_clk=~cpu_clk;always #4 ui_clk=~ui_clk;
 reg cpu_rst=1,halt=0,reset_hold=1,ready=0;
 reg [7:0] cfg=1,cfg_ext=0;reg[63:0] keys=0;reg restore=0;wire vic_mode,low_profile,video_ntsc;reg [4:0] joy1=0,joy2=0;
 reg load_req=0,load_we=1;reg[23:0]load_addr=0;reg[7:0]load_data=0;
 wire load_done;wire[7:0]load_q;wire halted,root_clk,video_reset;
 reg [19:0] exec_target=0;reg exec_req=0;wire exec_done;
 wire [7:0] diag_flags;wire [31:0] diag_cpu,diag_steps;
 wire[23:0]rgb888;wire hblank,vblank,dotst;wire[31:0]frames;wire[17:0]audio;
 wire[26:0]c_addr;wire[2:0]c_cmd;wire c_en,c_wdf_wren;
 wire[127:0]c_wdf_data;wire[15:0]c_wdf_mask;
 reg [127:0] c_rd_data=0;reg c_rd_valid=0;
 reg[7:0]display[0:125999];
 reg[7:0]ram[0:1048575];integer wait_read=0;reg[19:0]ra;
 wire c_rdy=wait_read==0;
 cbm2_machine dut(.gfx_active(),.*,.ui_rst(1'b0),.c_wdf_rdy(c_rdy),.drive_ctl(8'd0),.mount_tgl(2'd0),.drive_sizes(64'd0),
  .drv_tgl(),.drv_addr(),.drv_we(),.drv_wdata(),.drv_be(),.drv_done_tgl(1'b0),.drv_rdata(128'd0),.drive_led());
 always @(posedge ui_clk)begin
  c_rd_valid<=0;
  if(wait_read>0)begin
   wait_read<=wait_read-1;
   if(wait_read==1)begin for(integer b=0;b<16;b++)c_rd_data[8*b+:8]<=ram[ra+b];c_rd_valid<=1;end
  end
  if(c_en&&c_rdy)begin
   if(c_cmd==0)begin
    for(integer b=0;b<16;b++)if(!c_wdf_mask[b])begin
     if(c_addr>=27'hE00000)display[((c_addr-27'hE00000)<<1)+b]<=c_wdf_data[b*8+:8];
     else ram[((c_addr-27'h800000)<<1)+b]<=c_wdf_data[b*8+:8];
    end
   end else begin ra<=((c_addr-27'h800000)<<1);wait_read<=15;end
  end
 end
 task put(input[23:0]a,input[7:0]d);
  begin
   @(negedge cpu_clk);load_addr=a;load_data=d;load_req=~load_req;
   while(load_done!=load_req)@(negedge cpu_clk);
  end
 endtask
 byte program_bytes[0:32]='{8'h78,8'hA9,8'h01,8'h85,8'h01,8'hA9,8'h00,8'h85,8'h02,8'hA9,8'h20,8'h85,8'h03,
  8'hA0,8'h00,8'hA9,8'h5A,8'h91,8'h02,8'hB1,8'h02,8'hC9,8'h5A,8'hD0,8'h05,
  8'h8D,8'h00,8'hD0,8'h4C,8'h1C,8'hE0,8'h00,8'h00};
 byte gfx_program[0:140]='{ 8'h78,8'hA9,8'h00,8'h85,8'h01,8'hA0,8'h00,8'hA9,8'h00,8'h85,8'h02,8'hA9,8'h02,8'h85,8'h03,8'hB1,8'h02,8'h8D,8'h01,8'hD0,8'hA9,8'h01,8'h85,8'h02,8'hA9,8'h02,8'h85,8'h03,8'hA9,8'h03,8'h91,8'h02,8'hB1,8'h02,8'h8D,8'h02,8'hD0,8'hA9,8'hFF,8'h85,8'h02,8'hA9,8'h03,8'h85,8'h03,8'hA9,8'h12,8'h91,8'h02,8'hA9,8'hFF,8'h85,8'h02,8'hA9,8'h04,8'h85,8'h03,8'hA9,8'h34,8'h91,8'h02,8'hA9,8'hFF,8'h85,8'h02,8'hA9,8'h05,8'h85,8'h03,8'hA9,8'h56,8'h91,8'h02,8'hA9,8'h00,8'h85,8'h02,8'hA9,8'h03,8'h85,8'h03,8'hA9,8'hA1,8'h91,8'h02,8'hA9,8'h00,8'h85,8'h02,8'hA9,8'h04,8'h85,8'h03,8'hA9,8'hB2,8'h91,8'h02,8'hA9,8'h00,8'h85,8'h02,8'hA9,8'h05,8'h85,8'h03,8'hA9,8'hC3,8'h91,8'h02,8'hA9,8'h00,8'h85,8'h02,8'hA9,8'h06,8'h85,8'h03,8'hA9,8'hE0,8'h91,8'h02,8'hA9,8'h01,8'h85,8'h02,8'hA9,8'h06,8'h85,8'h03,8'hA9,8'h03,8'h91,8'h02,8'hA9,8'h5A,8'h8D,8'h00,8'hD0,8'h4C,8'h8A,8'hE0 };
 byte video_program[0:142]='{ 8'hA9,8'h00,8'h8D,8'h00,8'hD8,8'hA9,8'h63,8'h8D,8'h01,8'hD8,8'hA9,8'h01,8'h8D,8'h00,8'hD8,8'hA9,8'h50,8'h8D,8'h01,8'hD8,8'hA9,8'h02,8'h8D,8'h00,8'hD8,8'hA9,8'h57,8'h8D,8'h01,8'hD8,8'hA9,8'h03,8'h8D,8'h00,8'hD8,8'hA9,8'h28,8'h8D,8'h01,8'hD8,8'hA9,8'h04,8'h8D,8'h00,8'hD8,8'hA9,8'h1A,8'h8D,8'h01,8'hD8,8'hA9,8'h05,8'h8D,8'h00,8'hD8,8'hA9,8'h00,8'h8D,8'h01,8'hD8,8'hA9,8'h06,8'h8D,8'h00,8'hD8,8'hA9,8'h19,8'h8D,8'h01,8'hD8,8'hA9,8'h07,8'h8D,8'h00,8'hD8,8'hA9,8'h19,8'h8D,8'h01,8'hD8,8'hA9,8'h08,8'h8D,8'h00,8'hD8,8'hA9,8'h00,8'h8D,8'h01,8'hD8,8'hA9,8'h09,8'h8D,8'h00,8'hD8,8'hA9,8'h0D,8'h8D,8'h01,8'hD8,8'hA9,8'h0A,8'h8D,8'h00,8'hD8,8'hA9,8'h20,8'h8D,8'h01,8'hD8,8'hA9,8'h0B,8'h8D,8'h00,8'hD8,8'hA9,8'h0D,8'h8D,8'h01,8'hD8,8'hA9,8'h0C,8'h8D,8'h00,8'hD8,8'hA9,8'h00,8'h8D,8'h01,8'hD8,8'hA9,8'h0D,8'h8D,8'h00,8'hD8,8'hA9,8'h00,8'h8D,8'h01,8'hD8,8'h4C,8'h8C,8'hE1 };
 reg monitor=0,mon_de=0, sampled_de=0;
 integer mon_x=0,mon_y=-1,mon_lines=0,mon_pixels=0;
 reg [23:0] expected_pixel;
 function [23:0] convert_pixel(input [7:0] p);
  convert_pixel=p==0?24'hA1B2C3:p==255?24'h123456:{p[7:5],p[7:5],p[7:6],p[4:2],p[4:2],p[4:3],{4{p[1:0]}}};
 endfunction
 reg expected_valid=0;reg [23:0] expected_pipe=0;
 always @(posedge root_clk)begin : check_composite
  reg valid;reg [23:0] previous;
  valid=expected_valid;previous=expected_pipe;expected_valid=0;
  if(monitor && dut.step_guest && dut.sample_pixel && !dut.reset_guest)begin
   sampled_de=dut.text_de;
   if(dut.raster_vb)begin mon_y=-1;mon_de=0;end
   else begin
    if(sampled_de)begin
     if(!mon_de)begin mon_x=0;mon_y=mon_y+1;end
     if(mon_x>=720 || mon_y>=350)$fatal(1,"CRTC active geometry %d %d",mon_x,mon_y);
     if(dut.text_on !== (mon_x<9))$fatal(1,"actual CRTC text mask shifted x=%d y=%d",mon_x,mon_y);
     expected_pipe=mon_x<9 ? 24'h123456 : convert_pixel(ram[1536+(mon_y/2)*360+mon_x/2]);
     expected_valid=1;mon_x=mon_x+1;mon_pixels=mon_pixels+1;
    end else if(mon_de)begin
     if(mon_x!=720)$fatal(1,"CRTC line width %d",mon_x);
     mon_lines=mon_lines+1;
    end
    mon_de=sampled_de;
   end
  end
  #1;
  if(valid && (!dotst || rgb888!==previous))$fatal(1,"actual CRTC composite got=%h expected=%h",rgb888,previous);
 end

 initial begin
  for(integer i=0;i<1048576;i++)ram[i]=0;
  #100;cpu_rst=0;
  for(integer i=0;i<33;i++)put(24'h108000+i,program_bytes[i]);
  put(24'h109FFC,8'h00);put(24'h109FFD,8'hE0);
  #100;ready=1;reset_hold=0;
  wait(dut.memory.local_ram[2048]==8'h5A);
  if(ram[20'h12000]!=8'h5A)$fatal(1,"6509 indirect bank write failed");
  halt=1;wait(halted);repeat(20)@(negedge cpu_clk);
  put(24'h022000,8'hA9);put(24'h022001,8'hA5); // LDA #$A5
  put(24'h022002,8'h8D);put(24'h022003,8'h00);put(24'h022004,8'h21); // STA $2100
  put(24'h022005,8'h4C);put(24'h022006,8'h05);put(24'h022007,8'h20); // JMP $2005
  exec_target=20'h22000;exec_req=1;halt=0;
  wait(exec_done==1);wait(ram[20'h22100]==8'hA5);
  reset_hold=1;ready=0;cfg=8'h50;repeat(2200)@(negedge cpu_clk);
  put(24'h012000,8'h00);put(24'h0FD000,8'h00);
  repeat(1500)@(negedge cpu_clk);cfg=8'h10;
  ready=1;reset_hold=0;
  wait(dut.memory.local_ram[2048]==8'h5A);
  if(!vic_mode || ram[20'h12000]!=8'h5A)$fatal(1,"P500 bank-1 or screen access failed");
  reset_hold=1;ready=0;cfg=1;cfg_ext=16;
  repeat(2200)@(negedge cpu_clk);
  for(integer i=0;i<$size(gfx_program);i++)put(24'h108000+i,gfx_program[i]);
  put(24'h0FD000,0);put(24'h0FD001,8'hFF);
  ready=1;reset_hold=0;
  wait(dut.memory.local_ram[2048]==8'h5A);
  if(!dut.gfx_active || dut.memory.local_ram[2049]!==0 || dut.memory.local_ram[2050]!==3 || dut.ramc_mode!==2 || ram[1536]!==8'hE0 || ram[1537]!==8'h03)
   $fatal(1,"6509 bank-0 GFX mapping/register access failed");

  joy1=5'b10001;repeat(10)@(negedge cpu_clk);
  if(dut.machine.joy_trig[6]!==0 || dut.machine.joy_dir[3]!==0)$fatal(1,"B-High GFX joystick input disabled");
  cfg=8'h81;repeat(10)@(negedge cpu_clk);
  if(dut.machine.joy_trig[7]!==0 || dut.machine.joy_dir[7]!==0)$fatal(1,"B-High swapped joystick mapping");
  joy1=0;cfg=1;
  // Program the real CRTC through the actual 6509, then verify a whole
  // 80x25 / 9x14 text frame over the guest bitmap, without forcing video nets.
  halt=1;wait(halted);repeat(10)@(negedge cpu_clk);
  for(integer i=0;i<$size(video_program);i++)put(24'h108100+i,video_program[i]);
  for(integer i=0;i<4096;i++)put(24'h10A000+i,(i/16)%128==1 ? 8'hFF : 0);
  for(integer i=0;i<2000;i++)put(24'h0FD000+i,i%80==0 ? 1 : 0);
  for(integer i=0;i<63000;i++)ram[1536+i]=(i*13)^(i/360);
  exec_target=20'hFE100;exec_req=~exec_req;halt=0;wait(exec_done==exec_req);
  // Allow a complete frame before observing, so the initial prefetch is fresh.
  repeat(2)begin wait(dut.raster_vb==1);wait(dut.raster_vb==0);end
  wait(dut.raster_vb==1);monitor=1;
  wait(mon_lines==350);monitor=0;
  if(mon_pixels!=252000 || dut.graphics.underruns!=0)$fatal(1,"CRTC integration pixels/underruns %d %d",mon_pixels,dut.graphics.underruns);
  $display("PASS boot: B/P500 KERNAL, freeze, direct execution, B-High forced Colors, joysticks/swapping, VERS/MOD0/palette/bitmap writes, actual 6509/CRTC 24-bit text/bitmap frame");$finish;
 end
 initial begin
  #100000000;
  $display("cpuAddr=%h bank=%h cycle=%d reset=%b busy=%b",dut.machine.cpuAddr,dut.machine.cpuPO,dut.machine.sysCycle,dut.machine.reset,dut.busy);
  $display("frames=%d vb=%b rawvb=%b de=%b monitor=%b monlines=%d mony=%d",frames,dut.raster_vb,dut.raw_vb,dut.text_de,monitor,mon_lines,mon_y);
  $display("CRTC total=%d displayed=%d vtotal=%d vdisplay=%d rasters=%d hcount=%d",dut.machine.crtc.r00_h_total,dut.machine.crtc.r01_h_displayed,dut.machine.crtc.r04_v_total,dut.machine.crtc.r06_v_displayed,dut.machine.crtc.r09_max_scanline_addr,dut.machine.crtc.h_counter);
  $fatal(1,"synthetic boot timeout");
 end
endmodule
