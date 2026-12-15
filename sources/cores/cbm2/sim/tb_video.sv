`timescale 1ns/1ps
module tb_video;
 wire vic_mode=0;
 wire low_profile=0,ntsc=0;
 reg sys_clk=0,ui_clk=0;always #14 sys_clk=~sys_clk;always #5 ui_clk=~ui_clk;
 reg sys_rst=1,ui_rst=1,dotst=0,hblank=1,vblank=1;
 reg[23:0]rgb888=24'h12AB34;
 wire quiet,frame_tgl;wire[7:0]latest,seq;wire[15:0]overruns,lines_out,e_acc,ui_dbg;
 wire[26:0]e_addr;wire[2:0]e_cmd;wire e_en,e_wdf_wren;
 wire[127:0]e_wdf_data;wire[15:0]e_wdf_mask;
 integer ticks=0,words=0;wire e_rdy=ticks%5!=0;
 reg [127:0] saved[0:359];
 cbm2_pixw #(.COLS(720),.LINES(400)) dut(.*,.fb_base(32'h1800000),.fb_stride(32'h120000));
 always @(posedge ui_clk)begin
  ticks<=ticks+1;
  if(e_en&&e_rdy)begin
   if(e_cmd!=0 || e_wdf_mask!=0 || !e_wdf_wren)$fatal(1,"bad framebuffer command");
   if(e_addr!=27'hC00000+8*words)$fatal(1,"bad framebuffer stride/address %h word %d",e_addr,words);
   saved[words]<=e_wdf_data;words<=words+1;
  end
 end
 task pixel(input hb,input vb,input [23:0]rgb);
  begin
   @(negedge sys_clk);dotst=1;hblank=hb;vblank=vb;rgb888=rgb;
   @(negedge sys_clk);dotst=0;
  end
 endtask
 initial begin
  #100;sys_rst=0;ui_rst=0;
  pixel(1,1,0);
  for(integer i=0;i<640;i++)pixel(0,0,24'h12AB34);
  pixel(1,0,0);repeat(1200)@(negedge sys_clk);
  for(integer i=0;i<720;i++)pixel(0,0,24'hEF5678);
  pixel(1,0,0);pixel(1,1,0);
  wait(latest[7]);repeat(3)@(negedge sys_clk);
  if(words!=360 || seq!=1 || overruns!=0)$fatal(1,"frame completion/word count failed %d %d %d",words,seq,overruns);
  for(integer i=0;i<160;i++)if(saved[i]!=={4{32'h0012AB34}})$fatal(1,"captured pixel order failed %d",i);
  for(integer i=160;i<180;i++)if(saved[i]!==0)$fatal(1,"short row padding failed");
  for(integer i=180;i<360;i++)if(saved[i]!=={4{32'h00EF5678}})$fatal(1,"720-dot counter failed %d",i);
  $display("PASS video: 720-pixel stride, 640-pixel padding, short-frame publication, DDR backpressure");$finish;
 end
 initial begin #1000000;$fatal(1,"video timeout");end
endmodule
