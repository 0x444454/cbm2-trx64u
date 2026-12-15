`timescale 1ns/1ps
module tb_keys;
 reg clk=0;always #5 clk=~clk;
 reg reset=1,restore=0;reg[63:0]keys=0;wire[10:0]ps2_key;
 reg toggle=0;reg[511:0]pressed=0;
 cbm2_keys dut(.*);
 always @(posedge clk)begin
  if(ps2_key[10]!=toggle)begin pressed[ps2_key[8:0]]<=ps2_key[9];toggle<=ps2_key[10];end
 end
 task check(input [63:0] k,input fn,input [511:0] expect_keys);
  begin keys=k;restore=fn;#40000;
   if(pressed!==expect_keys)$fatal(1,"keys=%h restore=%b got=%h expected=%h",k,fn,pressed,expect_keys);
  end
 endtask
 task fnkey(input integer k,input [8:0] code,input bit shifted);
  begin
   check(0,1,0);
   check(64'd1<<k,1,(512'd1<<code)|(shifted?(512'd1<<9'h012):512'd0));
   check(64'd1<<k,0,0); // FN released first, no normal key leakage
   check(0,0,0);
  end
 endtask
 initial begin
  #100;reset=0;
  check(64'd1<<10,0,512'd1<<9'h01c);
  check((64'd1<<15)|(64'd1<<4)|(64'd1<<2),0,(512'd1<<9'h006)|(512'd1<<9'h16b));
  check(0,0,0);
  fnkey(56,9'h005,0);fnkey(59,9'h006,0);fnkey(8,9'h004,0);fnkey(11,9'h00c,0);
  fnkey(16,9'h003,0);fnkey(19,9'h00b,0);fnkey(24,9'h083,0);fnkey(27,9'h00a,0);
  fnkey(32,9'h001,0);fnkey(35,9'h009,0);
  fnkey(57,9'h076,0);fnkey(58,9'h00d,0);fnkey(17,9'h17d,0);fnkey(38,9'h17d,1);
  fnkey(26,9'h17a,0);fnkey(39,9'h17a,1);
  // C=+A -> Ctrl+keypad1; C=+I -> Ctrl+2; C=+Y -> Alt+Ctrl+keypad slash.
  check((64'd1<<61)|(64'd1<<10),0,(512'd1<<9'h014)|(512'd1<<9'h069));
  check((64'd1<<61)|(64'd1<<33),0,(512'd1<<9'h014)|(512'd1<<9'h01e));
  check((64'd1<<61)|(64'd1<<25),0,(512'd1<<9'h014)|(512'd1<<9'h011)|(512'd1<<9'h14a));
  check(0,0,0);
  check((64'd1<<15)|(64'd1<<59),0,(512'd1<<9'h012)|(512'd1<<9'h052)); // quote
  check((64'd1<<52)|(64'd1<<35),0,512'd1<<9'h045); // shifted 0
  check((64'd1<<10)|(64'd1<<31),0,(512'd1<<9'h01c)|(512'd1<<9'h02a)); // A+V
  check(0,0,0);
  $display("PASS keys: FN, graphics, symbols, cursors, multi-key and release");$finish;
 end
endmodule
