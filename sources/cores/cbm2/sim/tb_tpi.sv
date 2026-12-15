`timescale 1ns/1ps
// Reproduce the Space Chase AIR read, empty dummy read, AIR write sequence.
module tb_tpi;
 reg clk=0;always #5 clk=~clk;
 reg res_n=0,cs_n=1,rw=1;reg [2:0] rs=0;reg [7:0] db_in=0;
 wire [7:0] db_out,pa_out,pb_out,pc_out,pa_oe,pb_oe,pc_oe;
 reg [7:0] pa_in=8'hff,pb_in=8'hff,pc_in=8'hff;
 mos_tpi dut(.*);
 task tick; repeat(4) @(negedge clk); endtask
 task wrreg(input [2:0] r,input [7:0] v);
  begin @(negedge clk);rs=r;db_in=v;rw=0;cs_n=0;@(negedge clk);cs_n=1;rw=1;tick;end
 endtask
 task air(input [7:0] expected);
  begin @(negedge clk);rs=7;rw=1;cs_n=0;@(posedge clk);#1;
   if(db_out!==expected)$fatal(1,"AIR got %h expected %h",db_out,expected);
   @(negedge clk);cs_n=1;tick;end
 endtask
 task pulse(input integer n);begin @(negedge clk);pc_in[n]=0;tick;pc_in[n]=1;tick;end endtask
 task irq(input bit active);begin tick;if(pc_out[5]!==!active)$fatal(1,"IRQ expected active=%b",active);end endtask
 initial begin
  tick;res_n=1;tick;wrreg(6,8'h03);wrreg(5,8'h11);
  repeat(8)begin pulse(0);irq(1);air(1);irq(0);air(0);wrreg(7,1);irq(0);end
  // Higher-priority I4 may preempt a servicing I0. A second I0 stays pending.
  pulse(0);irq(1);air(1);pulse(4);irq(1);air(16);pulse(0);irq(0);
  air(0);wrreg(7,16);irq(0);wrreg(7,1);irq(1);air(1);wrreg(7,1);irq(0);
  // Non-priority mode, clean reset, repeated IRQ0.
  res_n=0;tick;res_n=1;tick;wrreg(6,1);wrreg(5,1);
  repeat(4)begin pulse(0);irq(1);air(1);air(0);wrreg(7,1);irq(0);end
  $display("PASS TPI: empty AIR read, repeated and nested IRQs");$finish;
 end
endmodule
