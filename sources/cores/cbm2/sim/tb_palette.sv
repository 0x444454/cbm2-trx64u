`timescale 1ns/1ps
module tb_palette;
 reg root_clk=0,ui_clk=0;always #14 root_clk=~root_clk;always #5 ui_clk=~ui_clk;
 reg reset_hold=1,ramc_reset=1,gfx_en=1;
 reg guest_ce=0,guest_we=0;reg [24:0]guest_addr=0;reg[7:0]guest_wdata=0;
 wire[7:0]guest_rdata;wire busy,ramc_init_busy;
 reg[7:0]palette_index=0;wire[23:0]palette_rgb;wire[1:0]gfx_mod0;
 reg load_req=0,load_we=0;reg[23:0]load_addr=0;reg[7:0]load_data=0;wire load_done;wire[7:0]load_q;
 wire c_en;
 cbm2_memory dut(.*,.chr_addr(14'd0),.chr_data(),.ramc_mode(2'd2),.color_addr(11'd0),.color_fg(),.color_bg(),
  .gfx_req(1'b0),.gfx_addr(16'd0),.gfx_done(),.gfx_data(),.drive_rom_wr(),.drive_rom_sel(),.drive_rom_addr(),.drive_rom_data(),
  .ui_rst(1'b0),.c_addr(),.c_cmd(),.c_rdy(1'b1),.c_wdf_rdy(1'b1),.c_wdf_data(),.c_wdf_mask(),.c_wdf_wren(),.c_rd_data(128'd0),.c_rd_valid(1'b0));
 always @(posedge ui_clk)if(c_en)$fatal(1,"palette/register access reached DDR");
 task access(input[15:0]a,input w,input[7:0]d,input[7:0]q);
  begin
   @(negedge root_clk);guest_addr=a;guest_we=w;guest_wdata=d;guest_ce=1;
   @(negedge root_clk);guest_ce=0;repeat(3)@(negedge root_clk);
   if(busy || (!w && guest_rdata!==q))$fatal(1,"palette CPU %h got %h expected %h",a,guest_rdata,q);
  end
 endtask
 task load(input[15:0]a,input w,input[7:0]d,input[7:0]q);
  begin
   @(negedge root_clk);load_addr=a;load_we=w;load_data=d;load_req=~load_req;
   while(load_done!=load_req)@(negedge root_clk);
   if(!w && load_q!==q)$fatal(1,"palette loader read %h got %h expected %h",a,load_q,q);
  end
 endtask
 function [23:0] defaults(input [7:0]p);
  defaults={p[7:5],p[7:5],p[7:6],p[4:2],p[4:2],p[4:3],{4{p[1:0]}}};
 endfunction
 initial begin
  repeat(3)@(negedge root_clk);ramc_reset=0;wait(!ramc_init_busy);reset_hold=0;
  access(16'h0201,0,0,0);
  for(integer i=0;i<256;i++)begin
   palette_index=i;repeat(2)@(negedge root_clk);
   if(palette_rgb!==defaults(i))$fatal(1,"initial palette %d",i);
   access(16'h0300+i,0,0,palette_rgb[23:16]);
   access(16'h0400+i,0,0,palette_rgb[15:8]);
   access(16'h0500+i,0,0,palette_rgb[7:0]);
  end
  for(integer i=0;i<256;i++)begin
   access(16'h0300+i,1,i^8'h12,0);
   load(16'h0400+i,1,i+8'h34,0);
   access(16'h0500+i,1,255-i,0);
  end
  for(integer i=0;i<256;i++)begin
   palette_index=i;repeat(2)@(negedge root_clk);
   if(palette_rgb!=={8'(i^8'h12),8'(i+8'h34),8'(255-i)})$fatal(1,"24-bit palette lookup %d %h",i,palette_rgb);
   load(16'h0300+i,0,0,i^8'h12);access(16'h0400+i,0,0,i+8'h34);load(16'h0500+i,0,0,255-i);
  end
  access(16'h0201,1,8'hFF,0);access(16'h0201,0,0,3);
  load(16'h0201,1,2,0);load(16'h0201,0,0,2);
  for(integer a=512;a<768;a++)if(a!=513)begin access(a,1,8'hA5,0);access(a,0,0,0);end
  // Both hard and soft guest resets use this same reset path.
  repeat(2)begin
   ramc_reset=1;reset_hold=1;repeat(3)@(negedge root_clk);
   if(gfx_mod0!==0)$fatal(1,"MOD0 reset");
   ramc_reset=0;wait(!ramc_init_busy);reset_hold=0;
   for(integer i=0;i<256;i++)begin
    palette_index=i;repeat(2)@(negedge root_clk);
    if(palette_rgb!==defaults(i))$fatal(1,"reset default palette %d",i);
   end
   access(16'h0300,1,8'h43,0);access(16'h0201,1,3,0);
  end
  $display("PASS palette: all 768 CPU/loader bytes, full 24-bit LUT, RGB332 defaults, MOD0 masks, reserved zeros, two reset cycles, no DDR commands");$finish;
 end
 initial begin #10000000;$fatal(1,"palette timeout");end
endmodule
