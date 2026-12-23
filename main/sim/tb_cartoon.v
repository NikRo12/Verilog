`timescale 1ns/1ns
module tb;
  reg clk=0; always #10 clk=~clk;
  reg s2=0;
  wire r1,g1,b1,r2,g2,b2,a,b,c,d,e,ck,lat,oe,xclk,pwd,rst,scl; wire sda; pullup(sda);
  top #(.DEB_BITS(8),.FRAME_TICKS(300000),.TICK_DIV(4),.T_PWD(3),.T_RST(3),.T_BOOT(3),.T_PAUSE(10),.T_SETTLE(10)) dut(
    clk,1'b0,s2,r1,g1,b1,r2,g2,b2,a,b,c,d,e,ck,lat,oe,xclk,pwd,rst,scl,sda,1'b0,1'b0,1'b0,8'h00);
  reg [3:0] ht[0:24*2048-1], hb[0:24*2048-1]; reg [17:0] hp[0:15];
  initial begin $readmemh("cartoon_top.hex",ht); $readmemh("cartoon_bot.hex",hb); $readmemh("cartoon_pal.hex",hp); end
  function [6:0] lv(input [5:0] v); lv = 7'($rtoi((v/63.0)*(v/63.0)*127.0+0.5)); endfunction
  function bit_of(input [5:0] v, input integer p); reg [6:0] l; begin l=lv(v); bit_of=l[p]; end endfunction
  integer col=0, checked=0, errs=0, tears=0, seqerr=0, frames_seen=0, wraps=0, pre_checked=0, pre_errs=0;
  reg [17:0] pt, pb; integer fr, row, pl;
  always @(posedge lat) col=0;
  always @(posedge ck) begin
    fr=dut.frame; row=dut.scan.row; pl=dut.scan.plane;
    pt=hp[ht[fr*2048+row*64+col]]; pb=hp[hb[fr*2048+row*64+col]];
    if(dut.cartoon) begin
      if({r1,g1,b1,r2,g2,b2}!=={bit_of(pt[17:12],pl),bit_of(pt[11:6],pl),bit_of(pt[5:0],pl),bit_of(pb[17:12],pl),bit_of(pb[11:6],pl),bit_of(pb[5:0],pl)}) errs=errs+1;
      checked=checked+1;
    end else pre_checked=pre_checked+1;
    col=col+1;
  end

  reg [4:0] pf=0;
  always @(posedge clk) begin
    if(dut.frame!==pf) begin
      if(!(dut.scan.row==0 && dut.scan.plane==0)) tears=tears+1;
      if(dut.frame!==((pf==23)?5'd0:pf+5'd1)) seqerr=seqerr+1;
      if(dut.frame==0) wraps=wraps+1;
      frames_seen=frames_seen+1; pf=dut.frame;
    end
  end
  integer sc=0; always @(posedge ck) if(!oe) sc=sc+1;
  initial begin
    #5000000; $display("camera mode first: cartoon=%b (expect 0), status shown", dut.cartoon);
    s2=1; #1000; s2=0; #1000;
    $display("glitch ignored: cartoon=%b (expect 0)", dut.cartoon);
    s2=1; #3000000; s2=0; #3000000;
    $display("after press: cartoon=%b (expect 1)", dut.cartoon);
    #400000000;
    $display("cartoon: pixels checked=%0d errors=%0d | frame changes=%0d wraps=%0d tears=%0d seq errors=%0d | oe low during shift=%0d",
             checked, errs, frames_seen, wraps, tears, seqerr, sc);
    s2=1; #3000000; s2=0; #3000000;
    $display("second press: cartoon=%b (expect 0)", dut.cartoon);
    $finish;
  end
endmodule
