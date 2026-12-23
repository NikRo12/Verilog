`timescale 1ns/1ns
module tb;
  reg clk=0; always #10 clk=~clk;
  reg key=0, key2=0; reg pclk=0, vsync=0, href=0; reg [7:0] d=0; reg vid=0;
  wire r1,g1,b1,r2,g2,b2,a,b,c,dd,e,ck,lat,oe,xclk,pwd,rst,scl; wire sda; pullup(sda);
  top #(.TICK_DIV(4),.T_PWD(3),.T_RST(3),.T_BOOT(3),.T_PAUSE(10),.T_SETTLE(10),.WATCH_BITS(21)) dut(
    clk,key,key2,r1,g1,b1,r2,g2,b2,a,b,c,dd,e,ck,lat,oe,xclk,pwd,rst,scl,sda,pclk,vsync,href,d);

  reg drv=0; assign sda = drv ? 1'b0 : 1'bz;
  integer n=0, byten=0; reg [7:0] sh; reg active=0, rd=0; reg [15:0] ra; reg [7:0] out;
  integer nw=0, regerr=0; reg [23:0] tab; reg [7:0] last503d=8'hxx;
  cam_regs ref_i(.index(nw[7:0]), .data());
  always @(negedge sda) if(scl===1) begin active=1; n=0; byten=0; rd=0; end
  always @(posedge sda) if(scl===1) active=0;
  always @(posedge scl) if(active) begin if(n<8) sh={sh[6:0],sda}; n=n+1; end
  always @(negedge scl) if(active && rst && !pwd) begin
    if(n==8) begin
      if(byten==0) begin if(sh[7:1]!=7'h3C) active=0; end
      else if(!rd) begin
        if(byten==1) ra[15:8]=sh; else if(byten==2) ra[7:0]=sh;
        else begin
          if(nw<248) begin if({ra,sh}!==ref_i.data) begin regerr=regerr+1; $display("mismatch at %0d: got %h, ref %h", nw, {ra,sh}, ref_i.data); end nw=nw+1; end
          if(ra==16'h503D) last503d=sh;
        end
      end
      drv = !(rd && byten>0);
    end else if(n==9) begin
      if(byten==0) rd=sh[0];
      n=0; byten=byten+1; drv=0;
      out = ra==16'h300A ? 8'h56 : ra==16'h300B ? 8'h40 : 8'h00;
      if(rd && byten==1) drv=!out[7];
    end else if(rd && byten==1 && n>0) drv=!out[7-n];
  end
  integer fr=0, bankfr0=-1, bankfr1=-1;

  function [15:0] pix(input integer x, input integer y);
    pix = {5'((x>>3)+fr*7), 6'((y>>2)+fr*5), 5'(x+y+fr*3)}; endfunction
  integer x,y; reg [15:0] p;
  task px(input h, input [7:0] v); begin href=h; d=v; #23 pclk=1; #23 pclk=0; end endtask
  initial begin
    wait(vid);
    forever begin
      repeat(4) begin vsync=1; px(0,0); end
      fr=fr+1; vsync=0; repeat(20) px(0,0);
      if(dut.cap.take) begin if(dut.wbank) bankfr1=fr; else bankfr0=fr; end
      for(y=0;y<192;y=y+1) begin
        for(x=0;x<256;x=x+1) begin p=pix(x,y); px(1,p[15:8]); px(1,p[7:0]); end
        repeat(12) px(0,0);
      end
    end
  end

  integer pulses=0, scanerr=0, lats=0;
  always @(posedge ck) begin pulses=pulses+1; if(!oe) scanerr=scanerr+1; end
  always @(posedge lat) begin if(pulses!=64||!oe||ck) scanerr=scanerr+1; pulses=0; lats=lats+1; end
  always @({a,b,c,dd,e}) if($time>0 && !oe) scanerr=scanerr+1;

  integer col=0, dataerr=0, checked=0; reg [17:0] et, eb;
  function [17:0] exp444(input integer ox, input integer oy, input integer f);
    integer i,j,sr,sg,sb,save; reg [15:0] q; begin
      save=fr; fr=f; sr=0; sg=0; sb=0;
      for(j=0;j<3;j=j+1) for(i=0;i<3;i=i+1) begin q=pix(32+3*ox+i,3*oy+j); sr=sr+q[15:11]; sg=sg+q[10:5]; sb=sb+q[4:0]; end
      fr=save; exp444={6'((sr*29)>>7),6'((sg*57)>>9),6'((sb*29)>>7)}; end endfunction
  function [6:0] lv(input [5:0] v); lv = key2 ? {v[5:2],v[5:3]} : 7'($rtoi((v/63.0)*(v/63.0)*127.0+0.5)); endfunction

  integer collide=0, swaps=0;
  always @(posedge pclk) if(dut.we && dut.wbank===dut.front) collide=collide+1;
  always @(dut.front) if($time>0) swaps=swaps+1;
  integer shown;
  reg check=0;
  function bit_of(input [5:0] v); reg [6:0] l; begin l=lv(v); bit_of=l[dut.plane]; end endfunction
  always @(posedge ck) begin
    if(check) begin
      shown = dut.front ? bankfr1 : bankfr0; et=exp444(col, dut.scan.row, shown); eb=exp444(col, dut.scan.row+32, shown);
      if({r1,g1,b1,r2,g2,b2}!=={bit_of(et[17:12]),bit_of(et[11:6]),bit_of(et[5:0]),bit_of(eb[17:12]),bit_of(eb[11:6]),bit_of(eb[5:0])}) dataerr=dataerr+1;
      checked=checked+1;
    end
    col=(col+1)%64;
  end
  integer i, memerr=0, on=0, tot=0;
  always @(posedge clk) begin tot=tot+1; if(!oe) on=on+1; end
  initial begin
    wait(dut.ready===1); $display("settings sent=%0d mismatches=%0d  status=%b (no pclk expected 001->101)", nw, regerr, dut.status);
    #90000000; $display("without video: status=%b show_video=%b", dut.status, dut.show_video);
    vid=1; #140000000;
    @(posedge dut.refresh_end); #100;
    shown = dut.front ? bankfr1 : bankfr0;
    for(i=0;i<4096;i=i+1) if((i<2048?dut.ram_top[{dut.front,i[10:0]}]:dut.ram_bot[{dut.front,i[10:0]}])!==exp444(i%64,i/64,shown)) memerr=memerr+1;
    $display("with video: show_video=%b shown frame=%0d errors in shown buffer=%0d", dut.show_video, shown, memerr);
    @(posedge lat); @(posedge clk); col=0; check=1; #40000000; check=0;
    $display("buffer swaps=%0d writes into shown buffer=%0d camera frames=%0d", swaps, collide, fr);
    $display("pixels checked on panel=%0d errors=%0d, scan errors=%0d, duty=%0d/1000", checked, dataerr, scanerr, on*1000/tot);
    key2=1; #1000000; @(posedge lat); @(posedge clk); col=0; checked=0; dataerr=0; check=1; #20000000; check=0;
    $display("S2 held (old look): pixels checked=%0d errors=%0d", checked, dataerr); key2=0;
    key=1; #20000000; $display("S1 held: reg 503D=%h", last503d);
    key=0; #20000000; $display("S1 released: reg 503D=%h ready=%b", last503d, dut.ready);
    $finish;
  end
  initial begin #1; force dut.ctrl.step=4'd1; force dut.ctrl.index=8'd1; #1; force dut.ctrl.step=4'd0; force dut.ctrl.index=8'd0; #1; release dut.ctrl.step; release dut.ctrl.index; end
  initial begin #900000000; $display("TIMEOUT nw=%0d mode=%0d", nw, dut.ctrl.mode); $finish; end
endmodule
