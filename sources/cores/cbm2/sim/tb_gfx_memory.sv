`timescale 1ns/1ps
module tb_gfx_memory;
 reg root_clk=0,ui_clk=0;
 always #7 root_clk=~root_clk;
 always #5 ui_clk=~ui_clk;
 reg reset_hold=0,guest_ce=0,guest_we=0;
 reg gfx_en=1;
 reg gfx_req=0;reg [15:0] gfx_addr=0;wire gfx_done;wire [127:0] gfx_data;
 reg [24:0] guest_addr=0;
 reg [7:0] guest_wdata=0;
 wire [7:0] guest_rdata;wire busy;
 reg [13:0] chr_addr=0;wire [7:0] chr_data;
 reg [1:0] ramc_mode=0;reg ramc_reset=0;wire ramc_init_busy;
 reg [10:0] color_addr=0;wire [7:0] color_fg,color_bg;
 reg load_req=0,load_we=0;reg [23:0] load_addr=0;reg [7:0] load_data=0;
 wire load_done;wire [7:0] load_q;
 wire [26:0] c_addr;wire [2:0] c_cmd;wire c_en,c_wdf_wren;
 wire [127:0] c_wdf_data;wire [15:0] c_wdf_mask;
 reg [127:0] c_rd_data=0;reg c_rd_valid=0;
 reg [7:0] ddr[0:1048575];integer count=0,delay_left=0,reads=0,writes=0;
 reg [19:0] read_addr;
 wire c_rdy=(count%7)!=0 && delay_left==0;
 wire c_wdf_ready=(count%11)!=0;
 cbm2_memory dut(.palette_index(8'd0),.palette_rgb(),.gfx_mod0(),.gfx_en(gfx_en),.*,.ui_rst(1'b0),.c_wdf_rdy(c_wdf_ready),.drive_rom_wr(),.drive_rom_sel(),.drive_rom_addr(),.drive_rom_data());
 always @(posedge ui_clk) begin
  count<=count+1;c_rd_valid<=0;
  if(delay_left>0)begin
   delay_left<=delay_left-1;
   if(delay_left==1)begin
    for(integer b=0;b<16;b++)c_rd_data[b*8+:8]<=ddr[read_addr+b];
    c_rd_valid<=1;
   end
  end
  if(c_en&&c_rdy&&(c_cmd!=0 || c_wdf_ready))begin
   if(!(c_addr>=27'h800000 && c_addr<27'h880000))$fatal(1,"DDR address wrong %h",c_addr);
   if(c_cmd==0)begin
    for(integer b=0;b<16;b++)if(!c_wdf_mask[b])begin
     ddr[((c_addr-27'h800000)<<1)+b]<=c_wdf_data[b*8+:8];
    end
    writes<=writes+1;
   end else begin read_addr<=((c_addr-27'h800000)<<1);delay_left<=3+(count%19);reads<=reads+1;end
  end
 end
 task access(input[24:0]a,input w,input[7:0]d,input[7:0]expect_q);
  begin
   @(negedge root_clk);guest_addr=a;guest_we=w;guest_wdata=d;guest_ce=1;
   @(negedge root_clk);guest_ce=0;
   repeat(3)@(negedge root_clk);
   while(busy)@(negedge root_clk);
   repeat(2)@(negedge root_clk);
   if(!w && guest_rdata!==expect_q)$fatal(1,"read %h got %h expected %h",a,guest_rdata,expect_q);
  end
 endtask
 task load(input[23:0]a,input w,input[7:0]d,input[7:0]expect_q);
  begin
   @(negedge root_clk);load_addr=a;load_we=w;load_data=d;load_req=~load_req;
   while(load_done!=load_req)@(negedge root_clk);
   if(!w && load_q!==expect_q)$fatal(1,"loader read mismatch %h %h",a,load_q);
  end
 endtask
 initial begin
  for(integer i=0;i<1048576;i++)ddr[i]=i[7:0]^8'hA5;
  repeat(10)@(negedge root_clk);
  for(integer b=0;b<16;b++)access(25'h12340+b,0,0,(8'h40+b)^8'hA5);
  if(reads!=1)$fatal(1,"cache did not reuse the line: %d reads",reads);
  for(integer b=0;b<16;b++)access(25'h12340+b,1,8'h60+b,0);
  for(integer b=0;b<16;b++)access(25'h12340+b,0,0,8'h60+b);
  if(writes!=16)$fatal(1,"masked writes missing");
  access(25'h42340,1,8'hBC,0);access(25'h12340,0,0,8'h60);access(25'h42340,0,0,8'hBC);
  reset_hold=1;
  for(integer b=0;b<16;b++)begin
   load(24'h22340+b,1,8'hA0+b,0);
   load(24'h22340+b,0,0,8'hA0+b);
  end
  load(24'h42340,0,0,8'hBC);
  load(24'h108000,1,8'hC3,0);load(24'h108000,0,0,8'hC3);
  load(24'h10A123,1,8'h7E,0);chr_addr=14'h2123;repeat(3)@(negedge root_clk);
  if(chr_data!==8'h7E)$fatal(1,"character mirror failed");
  load(24'h0FD000,1,8'h39,0);load(24'h0FD000,0,0,8'h39);
  load(24'h112000,1,8'h5A,0);load(24'h113FFF,1,8'hC7,0);
  load(24'h112000,0,0,8'h5A);load(24'h113FFF,0,0,8'hC7);
  reset_hold=0;
  access(25'h1032000,0,0,8'h5A);access(25'h1033FFF,0,0,8'hC7);
  access(25'h1032000,1,8'h11,0);access(25'h1032000,0,0,8'h5A);
  access(25'h1008000,0,0,8'hC3);access(25'hFD000,0,0,8'h39);
  // The two RAM planes must not alias system RAM or each other.
  access(25'hFC000,0,0,8'hFF);access(25'hFC000,1,8'h12,0);
  ramc_mode=1;ramc_reset=1;reset_hold=1;repeat(2)@(negedge root_clk);
  while(ramc_init_busy)@(negedge root_clk);
  ramc_reset=0;reset_hold=0;
  access(25'hFC000,0,0,8'hFF);access(25'hFC800,0,0,8'hFF);
  access(25'hFC7FF,1,8'hE0,0);access(25'hFCFFF,1,8'h03,0);
  color_addr=11'h7FF;repeat(3)@(negedge root_clk);
  if(color_fg!==8'hE0 || color_bg!==8'h03)$fatal(1,"color port mismatch");
  load(24'h0FC123,1,8'h1C,0);load(24'h0FC123,0,0,8'h1C);
  access(25'hFC123,0,0,8'h1C);access(25'hFD000,0,0,8'h39);
  ramc_mode=2;ramc_reset=1;reset_hold=1;repeat(2)@(negedge root_clk);
  while(ramc_init_busy)@(negedge root_clk);
  ramc_reset=0;reset_hold=0;
  access(25'hFC000,0,0,8'hFF);access(25'hFC7FF,0,0,8'hFF);
  access(25'hFC800,0,0,8'h00);access(25'hFCFFF,0,0,8'h00);
  access(25'hFC800,1,8'hFC,0);ramc_reset=1;reset_hold=1;
  repeat(2)@(negedge root_clk);while(ramc_init_busy)@(negedge root_clk);
  ramc_reset=0;reset_hold=0;access(25'hFC800,0,0,8'h00);
  // Every graphics byte, all RGB332 values, every output lane and row boundary.
  for(integer p=0;p<63000;p++)begin
   access(25'h0600+p,1,((p*13)^(p/360)),0);
   if(ddr[1536+p]!==(((p*13)^(p/360))&255))$fatal(1,"original byte missing %d",p);

  end
  for(integer a=512;a<768;a++)begin
   if(a!=513)begin access(a,1,8'hA5,0);access(a,0,0,0);
   load(a,1,8'h5A,0);load(a,0,0,0);end
  end
  load(24'h000600,1,8'hE0,0);load(24'h00FC17,1,8'h03,0);
  access(25'h000600,0,0,8'hE0);access(25'h00FC17,0,0,8'h03);
  access(25'h00FC18,1,8'hA5,0);access(25'h00FFFF,1,8'h5A,0);
  gfx_en=0;access(25'h000600,1,8'h1C,0);
  // The independent raster port sees the original DDR bytes with no RGB copy.
  for(integer a=1536;a<64536;a+=16)begin
   @(negedge root_clk);gfx_addr=a;gfx_req=~gfx_req;
   while(gfx_done!=gfx_req)@(negedge root_clk);
   for(integer b=0;b<16;b++)if(gfx_data[b*8+:8]!==ddr[a+b])$fatal(1,"raster burst mismatch %h",a+b);
  end
  $display("PASS GFX memory: all 63000 RGB332 pixels, row/lane bounds, CPU and loader writes, reserved registers, independent raster bursts, DDR stalls");$finish;
 end
 initial begin #300000000;$fatal(1,"GFX memory timeout");end
endmodule
