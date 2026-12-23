`timescale 1ns/1ns
module tb;
  reg clk=0; always #10 clk=~clk;
  wire r1,g1,b1,r2,g2,b2,a,b,c,d,e,ck,lat,oe;
  top dut(clk,r1,g1,b1,r2,g2,b2,a,b,c,d,e,ck,lat,oe);
  integer pulses=0, lats=0, errs=0, on=0, tot=0; reg [4:0] exp=0;
  always @(posedge ck) begin pulses=pulses+1; if(!oe) errs=errs+1; end
  always @(posedge lat) begin
    if(pulses!=64 || !oe || ck || {e,d,c,b,a}!==exp) errs=errs+1;
    pulses=0; exp=exp+1; lats=lats+1; end
  always @({a,b,c,d,e}) if($time>0 && !oe) errs=errs+1;
  always @(posedge clk) begin tot=tot+1; if(!oe) on=on+1; end
  initial begin #3000000; $display("rows=%0d errors=%0d duty=%0d/1000 color=%0d",lats,errs,on*1000/tot,dut.color); $finish; end
endmodule
