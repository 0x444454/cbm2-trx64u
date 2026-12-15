`timescale 1ns/1ps
module tb_video_frames;
 reg sys_clk=0,ui_clk=0;always #14 sys_clk=~sys_clk;always #5 ui_clk=~ui_clk;
 reg sys_rst=1,ui_rst=1,dotst=0,hblank=1,vblank=1;
 reg vic_mode=0,low_profile=0,ntsc=0;
 reg[23:0]rgb888=0;
 wire quiet,frame_tgl;wire[7:0]latest,seq;wire[15:0]overruns,lines_out,e_acc,ui_dbg;
 wire[26:0]e_addr;wire[2:0]e_cmd;wire e_en,e_wdf_wren;
 wire[127:0]e_wdf_data;wire[15:0]e_wdf_mask;
 integer ticks=0,words=0,cols=720,rows=400,source_cols=720,frame_no=0;
 integer row_no,pixel_no;reg [31:0]expected_pixel;
 wire e_rdy=ticks%5!=0;
 cbm2_pixw #(.COLS(720),.LINES(400)) dut(.*,.fb_base(32'h1800000),.fb_stride(32'h120000));
 always @(posedge ui_clk)begin
  ticks<=ticks+1;
  if(e_en&&e_rdy)begin
   if(e_addr!=27'hC00000+(frame_no%4)*27'h90000+8*words)$fatal(1,"noncompact frame %d address %h word %d",frame_no,e_addr,words);
   row_no=words/(cols/4);
   for(integer lane=0;lane<4;lane=lane+1)begin
    pixel_no=(words%(cols/4))*4+lane;
    expected_pixel=pixel_no<source_cols ? ((24'h123456 ^ ((low_profile?(row_no/2+1):(row_no+1))*24'h010101)) & 32'h00FFFFFF) : 0;
    if(e_wdf_data[lane*32+:32]!==expected_pixel)$fatal(1,"frame %d row %d pixel %d data %h expected %h",frame_no,row_no,pixel_no,e_wdf_data[lane*32+:32],expected_pixel);
   end
   words<=words+1;
  end
 end
 task pixel(input hb,input vb,input [23:0]rgb);
  begin
   @(negedge sys_clk);dotst=1;hblank=hb;vblank=vb;rgb888=rgb;
   @(negedge sys_clk);dotst=0;
  end
 endtask
 task frame(input v,input l,input n,input integer w,input integer h,input integer sw);
  begin
   vic_mode=v;low_profile=l;ntsc=n;cols=w;rows=h;source_cols=sw;words=0;
   pixel(1,1,0);
   for(integer y=0;y<h;y=y+1)begin
    for(integer x=0;x<sw;x=x+1)pixel(0,0,24'h123456 ^ ((y+1)*24'h010101));
    pixel(1,0,0);repeat(40)@(negedge sys_clk);
   end
   pixel(1,1,0);
   wait(seq==frame_no+1);repeat(100)@(negedge sys_clk);
   if(words!=(cols/4)*rows*(low_profile?2:1) || overruns!=0)$fatal(1,"frame %d count %d overruns %d",frame_no,words,overruns);
   if(seq!=frame_no+1)$fatal(1,"duplicate frame publication");
   frame_no=frame_no+1;
  end
 endtask
 initial begin
  #100;sys_rst=0;ui_rst=0;
  frame(0,0,0,720,400,720);
  frame(0,1,0,640,200,640);
  frame(1,0,0,384,270,382);
  frame(1,0,1,408,250,404);
  frame(0,0,0,720,400,720); // Ring wraps and geometry grows again.
  $display("PASS full video frames: all profiles, vertical doubling, partial words, mode transitions, buffer rotation, one publication per frame");$finish;
 end
 initial begin #100000000;$fatal(1,"full-frame video timeout");end
endmodule
