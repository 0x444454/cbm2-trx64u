`timescale 1ns/1ps
module tb_gfx_video;
 reg clk=0,ui_clk=0;always #14 clk=~clk;always #5 ui_clk=~ui_clk;
 reg reset=1,enable=1,dotst=0,hblank=1,vblank=1,text_on=0,text_de=0;
 reg [23:0] text_rgb=0;reg [7:0]text_color=0;
 wire out_dotst,out_hblank,out_vblank;wire [23:0]rgb;wire[15:0]underruns;
 wire [1:0]mod0;wire[7:0]palette_index;wire[23:0]palette_rgb;
 wire ramc_init_busy;
 reg bg_start=0,bg_done=0;
 wire req,done;wire [15:0] addr;wire [127:0] data;
 cbm2_gfx dut(.*);
 wire [26:0] c_addr;wire [2:0] c_cmd;wire c_en,c_wdf_wren;
 wire [127:0] c_wdf_data;wire [15:0] c_wdf_mask;
 reg [127:0] c_rd_data=0;reg c_rd_valid=0;
 reg guest_ce=0,guest_we=0;reg[24:0]guest_addr=0;reg[7:0]guest_wdata=0;
 wire [7:0] guest_rdata;wire busy;
 reg [7:0] ram[0:1048575];integer ticks=0,latency=0;reg[19:0] read_addr;
 wire c_rdy=(ticks%7)!=0 && latency==0;wire c_wdf_rdy=(ticks%11)!=0;
 cbm2_memory memory(.root_clk(clk),.reset_hold(reset),.gfx_en(enable),.palette_index(palette_index),.palette_rgb(palette_rgb),.gfx_mod0(mod0),
  .gfx_req(req),.gfx_addr(addr),.gfx_done(done),.gfx_data(data),
  .guest_ce(guest_ce),.guest_we(guest_we),.guest_addr(guest_addr),.guest_wdata(guest_wdata),.guest_rdata(guest_rdata),.busy(busy),
  .chr_addr(14'd0),.chr_data(),.ramc_mode(2'd0),.ramc_reset(reset),.ramc_init_busy(ramc_init_busy),
  .color_addr(11'd0),.color_fg(),.color_bg(),.load_req(1'b0),.load_we(1'b0),.load_addr(24'd0),.load_data(8'd0),.load_done(),.load_q(),
  .drive_rom_wr(),.drive_rom_sel(),.drive_rom_addr(),.drive_rom_data(),
  .ui_clk(ui_clk),.ui_rst(1'b0),.c_addr(c_addr),.c_cmd(c_cmd),.c_en(c_en),.c_rdy(c_rdy),.c_wdf_rdy(c_wdf_rdy),
  .c_wdf_data(c_wdf_data),.c_wdf_mask(c_wdf_mask),.c_wdf_wren(c_wdf_wren),.c_rd_data(c_rd_data),.c_rd_valid(c_rd_valid));
 always @(posedge ui_clk)begin
  ticks<=ticks+1;c_rd_valid<=0;
  if(latency>0)begin
   latency<=latency-1;
   if(latency==1)begin
    for(integer b=0;b<16;b++)c_rd_data[8*b+:8]<=ram[read_addr+b];
    c_rd_valid<=1;
   end
  end
  if(c_en&&c_rdy&&(c_cmd!=0 || c_wdf_rdy))begin
   if(c_addr<27'h800000 || c_addr>=27'h880000)$fatal(1,"raster escaped guest RAM %h",c_addr);
   if(c_cmd==0)begin
    for(integer b=0;b<16;b++)if(!c_wdf_mask[b])ram[((c_addr-27'h800000)<<1)+b]<=c_wdf_data[8*b+:8];
   end else begin read_addr<=((c_addr-27'h800000)<<1);latency<=2+ticks%17;end
  end
 end
 function [23:0] rgb332(input [7:0] p);
  reg[7:0]r,g,b;
  begin r=(((p>>5)&7)*255+3)/7;g=(((p>>2)&7)*255+3)/7;b=(p&3)*85;rgb332={r,g,b};end
 endfunction
 reg [23:0] pal[0:255];
 reg [23:0] expected_input=0,expected_delay=0;
 reg valid_delay=0,hb_delay=1,vb_delay=1;
 integer checked=0;
 always @(posedge clk)begin : scoreboard
  reg[23:0]expected;reg valid,hb,vb;
  expected=expected_delay;valid=valid_delay;hb=hb_delay;vb=vb_delay;
  expected_delay=expected_input;valid_delay=dotst&&!reset;hb_delay=hblank;vb_delay=vblank;
  #1;
  if(!reset && valid)begin
   if(!out_dotst || out_hblank!==hb || out_vblank!==vb)$fatal(1,"raster pipeline mismatch");
   if(rgb!==expected)$fatal(1,"pixel %d got %h expected %h",checked,rgb,expected);
   checked=checked+1;
  end
 end
 task pixel(input hb,input vb,input de,input on,input [7:0] idx,input [23:0]txt,input [23:0]expected);
  begin
   @(negedge clk);dotst=1;hblank=hb;vblank=vb;text_de=de;text_on=on;text_color=idx;text_rgb=txt;expected_input=expected;
   @(negedge clk);dotst=0;
  end
 endtask
 task cpu(input[24:0]a,input w,input[7:0]d);
  begin
   @(negedge clk);guest_addr=a;guest_we=w;guest_wdata=d;guest_ce=1;
   @(negedge clk);guest_ce=0;
   repeat(3)@(negedge clk);while(busy)@(negedge clk);
   if(!w && guest_rdata!==d)$fatal(1,"concurrent CPU read misrouted");
  end
 endtask
 task blank;
  begin for(integer i=0;i<1200;i++)pixel(1,1,0,0,0,0,0);end
 endtask
 task active_frame;
  reg on;reg[7:0]idx;reg[23:0]txt,expected;integer p;
  begin
   for(integer y=0;y<353;y++)begin
    for(integer i=0;i<20;i++)pixel(1,0,0,0,0,0,0);
    for(integer i=0;i<13;i++)pixel(0,0,0,0,0,24'h123456,24'h123456);
    for(integer x=0;x<720;x++)begin
     on=(x%9==0) || (x>=36 && x<54);
     idx=on ? (x%18==0 ? 0 : 8'hE5) : ((x>=54 && x<72)?8'h1C:0);
     txt=rgb332(idx);p=((y-3)/2)*360+x/2;
     if(y<3)expected=txt;
     else if(on || idx!=0)expected=mod0[1]?pal[idx]:txt;
     else expected=mod0[0]?pal[ram[1536+p]]:0;
     pixel(0,0,y>=3,on,idx,txt,expected);
    end
    for(integer i=0;i<19;i++)pixel(0,0,0,0,0,0,0);
   end
  end
 endtask
 initial begin
  for(integer i=0;i<1048576;i++)ram[i]=0;
  for(integer i=0;i<256;i++)pal[i]=rgb332(i);
  for(integer p=0;p<63000;p++)ram[1536+p]=(p*13)^(p/360);
  repeat(20)@(negedge clk);reset=0;wait(!ramc_init_busy);bg_start=1;
  blank();active_frame(); // MOD0=0: visible text, black behind transparent BG.
  wait(bg_done);cpu(25'h0201,1,1);
  blank();active_frame(); // Default RGB332-equivalent palette.
  for(integer i=0;i<256;i++)begin
   pal[i]={8'(i^8'h12),8'(i+8'h34),8'(255-i)};
   cpu(25'h0300+i,1,pal[i][23:16]);cpu(25'h0400+i,1,pal[i][15:8]);cpu(25'h0500+i,1,pal[i][7:0]);
  end
  cpu(25'h0201,1,3);blank();active_frame(); // Both layers use full 24-bit entries.
  cpu(25'h0201,1,2);blank();active_frame(); // Palette text over black, entry 0 ignored for BG.
  cpu(25'h0201,1,1);wait(dut.fetching && dut.fetch_word==3);
  reset=1;repeat(7)@(negedge clk);reset=0;wait(!ramc_init_busy);
  for(integer i=0;i<256;i++)pal[i]=rgb332(i);
  if(mod0!==0)$fatal(1,"MOD0 reset failed");
  cpu(25'h0201,1,1);blank();active_frame();
  if(underruns!=0)$fatal(1,"raster underruns %d",underruns);
  enable=0;
  for(integer i=0;i<100;i++)pixel(0,0,1,0,0,24'h123456,24'h123456);
  repeat(4)@(negedge clk);
  $display("PASS GFX video: 24-bit palette, all MOD0 combinations, opaque foreground index 0, transparent background index 0, nonzero background colors, 720x350 composite, all 63000 pixels, reset during fetch, CPU arbitration");$finish;
 end
 initial begin
  wait(bg_start);
  for(integer i=0;i<300;i++)begin
   cpu(25'h12345,1,i);
   if(ram[20'h12345]!==i[7:0])$fatal(1,"concurrent CPU write lost");
   cpu(25'h12345,0,i);
  end
  bg_done=1;
 end
 initial begin #150000000;$fatal(1,"GFX video timeout");end
endmodule
