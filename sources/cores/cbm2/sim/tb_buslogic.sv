`timescale 1ns/1ps
module tb_buslogic;
 reg clk_sys=0;always #5 clk_sys=~clk_sys;
 reg model=1, profile=1,gfx_en=0;
 reg [1:0] ramSize=0,ramc_mode=0;
 reg [7:0] cpuSeg=0;
 reg [15:0] cpuAddr=16'h2000;
 reg cpuWe=0;
 wire [7:0] cpuDi;
 wire [24:0] systemAddr;
 wire systemWe,cs_ram;
 cbm2_buslogic dut(.model(model),.gfx_en(gfx_en),.profile(profile),.ramSize(ramSize),.ramc_mode(ramc_mode),
  .ipcEn(1'b0),.extbankrom(3'd0),.extbankram(4'd0),.clk_sys(clk_sys),.reset(1'b0),
  .erase_colram(1'b0),.erase_colram_addr(10'd0),.phase(1'b0),.cpuCycle(1'b1),
  .cpuAddr(cpuAddr),.cpuSeg(cpuSeg),.cpuDo(8'h22),.cpuDi(cpuDi),.cpuWe(cpuWe),
  .vidCycle(1'b0),.vicAddr(16'd0),.crtcAddr(11'd0),.vidDi(),.dramon(1'b1),
  .vicdotsel(1'b0),.statvid(1'b0),.systemAddr(systemAddr),.systemWe(systemWe),
  .ramData(8'hA5),.cs_ram(cs_ram),.cs_vic(),.cs_crtc(),.cs_sid(),.cs_ipcia(),
  .cs_cia(),.cs_acia(),.cs_tpi1(),.cs_tpi2(),.procvid(),.vicData(8'd0),
  .crtcData(8'd0),.sidData(8'd0),.ipciaData(8'd0),.ciaData(8'd0),
  .aciaData(8'd0),.tpi1Data(8'd0),.tpi2Data(8'd0));
 integer n;reg expected;
 initial begin
  for(integer m=0;m<2;m++)begin
   model=m;
   for(integer s=0;s<4;s++)begin
    ramSize=s;n=s==0?2:s==1?4:s==2?8:14;
    for(integer b=0;b<15;b++)begin
     cpuSeg=b;cpuAddr=16'h2000;cpuWe=0;#10;
     expected=m?(b>=1&&b<=n):(b<n);
     if(cs_ram!==expected || cpuDi!==(expected?8'hA5:8'hFF))
      $fatal(1,"RAM decode model=%d size=%d bank=%d",m,s,b);
    end
   end
  end
  model=1;cpuSeg=15;cpuAddr=16'hC000;ramc_mode=0;#10;
  if(cs_ram!==0||cpuDi!==8'hFF)$fatal(1,"B-model Cxxx off");
  for(integer s=1;s<3;s++)begin
   ramc_mode=s;cpuWe=1;#10;
   if(!cs_ram||!systemWe||systemAddr!==25'h0FC000)$fatal(1,"Cxxx RAM mode");
  end
  model=0;#10;
  if(!cs_ram||systemWe||!systemAddr[24]||systemAddr[15:0]!==16'hA000)
    $fatal(1,"P-model character ROM decode");
  model=1;cpuSeg=0;ramc_mode=0;
  for(integer high=0;high<2;high++)for(integer en=0;en<2;en++)begin
   profile=high;gfx_en=en;
   for(integer a=2;a<65536;a++)begin
    cpuAddr=a;cpuWe=0;#1;
    if(high && en && a>=768)begin
     if(!cs_ram || cpuDi!==8'hA5)$fatal(1,"GFX bitmap decode %h",a);
    end else if(high && en && a>=512)begin
     if(!cs_ram || cpuDi!==8'hA5 || systemWe)$fatal(1,"GFX VERS/reserved decode %h",a);
    end else if(cs_ram || cpuDi!==8'hFF)$fatal(1,"unmapped B bank0 %h",a);
   end
  end
  cpuAddr=16'h0200;cpuWe=1;#1;
  if(systemWe || cpuDi!==8'hA5)$fatal(1,"VERS writes must be ignored");
  cpuAddr=16'h0201;#1;if(!cs_ram || !systemWe)$fatal(1,"MOD0 write not routed");
  model=0;cpuAddr=16'h0200;#1;
  if(!cs_ram || cpuDi!==8'hA5)$fatal(1,"GFX flag changed P500 RAM");
  $display("PASS buslogic: all banks and capacities, Cxxx modes, P500 character ROM");$finish;
 end
endmodule
