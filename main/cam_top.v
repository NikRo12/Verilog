module top (
    input  wire clk,
    input  wire key_s1,
    input  wire key_s2,
    output wire hub_r1, hub_g1, hub_b1,
    output wire hub_r2, hub_g2, hub_b2,
    output wire hub_a, hub_b, hub_c, hub_d, hub_e,
    output wire hub_clk, hub_lat, hub_oe,
    output reg  cam_xclk = 1'b0,
    output wire cam_pwd,
    output wire cam_rst,
    output wire cam_scl,
    inout  wire cam_sda,
    input  wire       cam_pclk, cam_vsync, cam_href,
    input  wire [7:0] cam_d
);
    parameter TICK_DIV = 625, T_PWD = 800, T_RST = 800, T_BOOT = 4000, T_PAUSE = 40000, T_SETTLE = 24000;
    parameter WATCH_BITS = 26;
    parameter NFRAMES = 24;
    parameter FRAME_TICKS = 4166666;
    parameter DEB_BITS = 20;

    always @(posedge clk) cam_xclk <= ~cam_xclk;

    wire       ready, cfg_error, bad_id;
    cam_ctrl #(.TICK_DIV(TICK_DIV), .T_PWD(T_PWD), .T_RST(T_RST), .T_BOOT(T_BOOT),
               .T_PAUSE(T_PAUSE), .T_SETTLE(T_SETTLE)) ctrl (
        .clk(clk), .test_bars(key_s1), .cam_pwd(cam_pwd), .cam_rst(cam_rst),
        .cam_scl(cam_scl), .cam_sda(cam_sda),
        .ready(ready), .no_answer(cfg_error), .bad_id(bad_id));

    wire        we, frame_tgl, pclk_tgl;
    wire [11:0] waddr;
    wire [17:0] wdata;
    wire        wbank, front_req;
    reg         front = 0;
    cam_capture cap (.pclk(cam_pclk), .vsync(cam_vsync), .href(cam_href), .d(cam_d),
                     .front_ack(front), .wbank(wbank), .front_req(front_req),
                     .we(we), .waddr(waddr), .wdata(wdata),
                     .frame_tgl(frame_tgl), .pclk_tgl(pclk_tgl));

    reg [2:0] fs = 0, ps = 0;
    always @(posedge clk) begin fs <= {fs[1:0], frame_tgl}; ps <= {ps[1:0], pclk_tgl}; end
    reg [WATCH_BITS-1:0] watch = 0;
    reg seen_frame = 0, seen_pclk = 0, frame_ok = 0, pclk_ok = 0;
    always @(posedge clk) begin
        watch <= watch + 1'b1;
        if (&watch) begin
            frame_ok <= seen_frame; pclk_ok <= seen_pclk; seen_frame <= 0; seen_pclk <= 0;
        end else begin
            if (fs[2] ^ fs[1]) seen_frame <= 1;
            if (ps[2] ^ ps[1]) seen_pclk  <= 1;
        end
    end

    wire show_video = ready && frame_ok;
    wire [2:0] status = cfg_error ? 3'b100 : bad_id ? 3'b110 : !ready ? 3'b001 :
                        !pclk_ok  ? 3'b101 : 3'b011;

    reg [17:0] ram_top [0:4095];
    reg [17:0] ram_bot [0:4095];
    always @(posedge cam_pclk) if (we && !waddr[11]) ram_top[{wbank, waddr[10:0]}] <= wdata;
    always @(posedge cam_pclk) if (we &&  waddr[11]) ram_bot[{wbank, waddr[10:0]}] <= wdata;

    wire [10:0] raddr;
    reg  [17:0] q_top, q_bot;
    always @(posedge clk) q_top <= ram_top[{front, raddr}];
    always @(posedge clk) q_bot <= ram_bot[{front, raddr}];

    wire refresh_end;
    reg [1:0] req_s = 0;
    always @(posedge clk) begin
        req_s <= {req_s[0], front_req};
        if (refresh_end) front <= req_s[1];
    end

    wire [2:0] plane;
    hub75_video scan (.clk(clk), .raddr(raddr), .plane_out(plane), .refresh_end(refresh_end),
        .addr_out({hub_e, hub_d, hub_c, hub_b, hub_a}),
        .hub_clk(hub_clk), .hub_lat(hub_lat), .hub_oe(hub_oe));

    reg [1:0] s2s = 0;
    reg s2_stable = 0, cartoon = 0;
    reg [DEB_BITS-1:0] dcnt = 0;
    always @(posedge clk) begin
        s2s <= {s2s[0], key_s2};
        if (s2s[1] == s2_stable) dcnt <= 0;
        else begin
            dcnt <= dcnt + 1'b1;
            if (&dcnt) begin s2_stable <= s2s[1]; if (s2s[1]) cartoon <= ~cartoon; end
        end
    end

    reg [3:0]  rom_t [0:NFRAMES*2048-1];
    reg [3:0]  rom_b [0:NFRAMES*2048-1];
    reg [17:0] pal   [0:15];
    initial begin
        $readmemh("cartoon_top.hex", rom_t);
        $readmemh("cartoon_bot.hex", rom_b);
        $readmemh("cartoon_pal.hex", pal);
    end
    reg [4:0] frame = 0;
    reg [3:0] idx_t, idx_b;
    always @(posedge clk) begin
        idx_t <= rom_t[{frame, raddr}];
        idx_b <= rom_b[{frame, raddr}];
    end

    reg [22:0] ftimer = 0;
    reg        fpend = 0;
    always @(posedge clk) begin
        if (ftimer == FRAME_TICKS - 1) begin ftimer <= 0; fpend <= 1; end
        else ftimer <= ftimer + 1'b1;
        if (refresh_end && fpend) begin
            fpend <= 0;
            frame <= (frame == NFRAMES - 1) ? 5'd0 : frame + 1'b1;
        end
    end

    wire [17:0] src_t = cartoon ? pal[idx_t] : q_top;
    wire [17:0] src_b = cartoon ? pal[idx_b] : q_bot;
    wire        show_any = cartoon || show_video;

    function [6:0] level;
        input [5:0] v;
        reg   [6:0] g;
        begin
            case (v)
                6'd0: g = 7'd0;
                6'd1: g = 7'd0;
                6'd2: g = 7'd0;
                6'd3: g = 7'd0;
                6'd4: g = 7'd1;
                6'd5: g = 7'd1;
                6'd6: g = 7'd1;
                6'd7: g = 7'd2;
                6'd8: g = 7'd2;
                6'd9: g = 7'd3;
                6'd10: g = 7'd3;
                6'd11: g = 7'd4;
                6'd12: g = 7'd5;
                6'd13: g = 7'd5;
                6'd14: g = 7'd6;
                6'd15: g = 7'd7;
                6'd16: g = 7'd8;
                6'd17: g = 7'd9;
                6'd18: g = 7'd10;
                6'd19: g = 7'd12;
                6'd20: g = 7'd13;
                6'd21: g = 7'd14;
                6'd22: g = 7'd15;
                6'd23: g = 7'd17;
                6'd24: g = 7'd18;
                6'd25: g = 7'd20;
                6'd26: g = 7'd22;
                6'd27: g = 7'd23;
                6'd28: g = 7'd25;
                6'd29: g = 7'd27;
                6'd30: g = 7'd29;
                6'd31: g = 7'd31;
                6'd32: g = 7'd33;
                6'd33: g = 7'd35;
                6'd34: g = 7'd37;
                6'd35: g = 7'd39;
                6'd36: g = 7'd41;
                6'd37: g = 7'd44;
                6'd38: g = 7'd46;
                6'd39: g = 7'd49;
                6'd40: g = 7'd51;
                6'd41: g = 7'd54;
                6'd42: g = 7'd56;
                6'd43: g = 7'd59;
                6'd44: g = 7'd62;
                6'd45: g = 7'd65;
                6'd46: g = 7'd68;
                6'd47: g = 7'd71;
                6'd48: g = 7'd74;
                6'd49: g = 7'd77;
                6'd50: g = 7'd80;
                6'd51: g = 7'd83;
                6'd52: g = 7'd87;
                6'd53: g = 7'd90;
                6'd54: g = 7'd93;
                6'd55: g = 7'd97;
                6'd56: g = 7'd100;
                6'd57: g = 7'd104;
                6'd58: g = 7'd108;
                6'd59: g = 7'd111;
                6'd60: g = 7'd115;
                6'd61: g = 7'd119;
                6'd62: g = 7'd123;
                6'd63: g = 7'd127;
                default: g = 7'd0;
            endcase
            level = g;
        end
    endfunction

    wire [6:0] r_t = level(src_t[17:12]), g_t = level(src_t[11:6]), b_t = level(src_t[5:0]),
               r_b = level(src_b[17:12]), g_b = level(src_b[11:6]), b_b = level(src_b[5:0]);

    assign hub_r1 = show_any ? r_t[plane] : status[2];
    assign hub_g1 = show_any ? g_t[plane] : status[1];
    assign hub_b1 = show_any ? b_t[plane] : status[0];
    assign hub_r2 = show_any ? r_b[plane] : status[2];
    assign hub_g2 = show_any ? g_b[plane] : status[1];
    assign hub_b2 = show_any ? b_b[plane] : status[0];
endmodule

module cam_capture (
    input  wire        pclk, vsync, href,
    input  wire [7:0]  d,
    input  wire        front_ack,
    output reg         wbank = 1,
    output reg         front_req = 0,
    output reg         we = 0,
    output reg  [11:0] waddr = 0,
    output reg  [17:0] wdata = 0,
    output reg         frame_tgl = 0,
    output wire        pclk_tgl
);
    reg        vs = 0, hr = 0, hr_d = 0;
    reg [7:0]  din = 0, first = 0;
    reg        second = 0;
    reg [9:0]  x = 0, y = 0;
    reg [1:0]  x3 = 0, y3 = 0;
    reg [5:0]  ox = 0, oy = 0;
    reg [9:0]  pdiv = 0;
    assign pclk_tgl = pdiv[9];

    reg [1:0] ack_s = 0;
    reg       take = 0;

    wire in_crop = (x >= 32) && (x < 224) && (y < 192);

    wire [4:0] pr = first[7:3];
    wire [5:0] pg = {first[2:0], din[7:5]};
    wire [4:0] pb = din[4:0];

    reg  [6:0] hsr = 0; reg [7:0] hsg = 0; reg [6:0] hsb = 0;
    wire [6:0] rowr = hsr + pr;
    wire [7:0] rowg = hsg + pg;
    wire [6:0] rowb = hsb + pb;
    reg  [27:0] line_acc [0:63];
    reg  [27:0] acc_q = 0;
    wire [8:0] totr = (y3 == 0 ? 9'd0  : acc_q[27:19]) + rowr;
    wire [9:0] totg = (y3 == 0 ? 10'd0 : acc_q[18:9])  + rowg;
    wire [8:0] totb = (y3 == 0 ? 9'd0  : acc_q[8:0])   + rowb;

    wire group_end = !vs && hr && second && in_crop && x3 == 2;
    always @(posedge pclk) begin
        acc_q <= line_acc[ox];
        if (group_end) line_acc[ox] <= {totr, totg, totb};
    end

    reg        sum_valid = 0;
    reg [8:0]  sr = 0, sb = 0;
    reg [9:0]  sg = 0;
    reg [11:0] sum_addr = 0;

    wire [13:0] mr = sr * 5'd29;
    wire [15:0] mg = sg * 6'd57;
    wire [13:0] mb = sb * 5'd29;

    reg done_pending = 0;

    always @(posedge pclk) begin
        pdiv <= pdiv + 1'b1;
        vs <= vsync; hr <= href; din <= d; hr_d <= hr;
        ack_s <= {ack_s[0], front_ack};

        sum_valid <= 0;
        if (group_end && y3 == 2) begin
            sum_valid <= take; sr <= totr; sg <= totg; sb <= totb; sum_addr <= {oy, ox};
        end

        we <= sum_valid;
        if (sum_valid) begin
            waddr <= sum_addr;
            wdata <= {mr[12:7], mg[14:9], mb[12:7]};
        end

        done_pending <= we && waddr == 12'hFFF;
        if (done_pending) begin
            front_req <= wbank; take <= 0; frame_tgl <= ~frame_tgl;
        end

        if (vs) begin
            y <= 0; y3 <= 0; oy <= 0; x <= 0; x3 <= 0; ox <= 0; second <= 0;

            if (ack_s[1] == front_req) begin wbank <= ~front_req; take <= 1; end
            else take <= 0;
        end else if (hr) begin
            second <= ~second;
            if (!second) first <= din;
            else begin
                if (in_crop) begin
                    if (x3 == 0) begin hsr <= pr;   hsg <= pg;   hsb <= pb;   end
                    else         begin hsr <= rowr; hsg <= rowg; hsb <= rowb; end
                    if (x3 == 2) begin x3 <= 0; ox <= ox + 1'b1; end
                    else x3 <= x3 + 1'b1;
                end
                x <= x + 1'b1;
            end
        end else begin
            second <= 0; x <= 0; x3 <= 0; ox <= 0;
            if (hr_d) begin
                y <= y + 1'b1;
                if (y3 == 2) begin y3 <= 0; oy <= oy + 1'b1; end
                else y3 <= y3 + 1'b1;
            end
        end
    end
endmodule

module hub75_video (
    input  wire        clk,
    output wire [10:0] raddr,
    output wire [2:0]  plane_out,
    output wire [4:0]  addr_out,
    output wire        refresh_end,
    output reg         hub_clk = 0,
    output reg         hub_lat = 0,
    output reg         hub_oe  = 1
);
    localparam BASE_ON = 3;
    localparam S_SHIFT = 3'd0, S_BLANK = 3'd1, S_LATCH = 3'd2,
               S_WAIT  = 3'd3, S_SHOW  = 3'd4, S_OFF   = 3'd5;
    reg [2:0] state = S_SHIFT;
    reg [7:0] cnt = 0;
    reg [4:0] row = 0, addr = 0;
    reg [2:0] plane = 0;

    assign raddr     = {row, cnt[7:2]};
    assign plane_out = plane;
    assign addr_out  = addr;
    wire [7:0] on_time = BASE_ON << plane;
    assign refresh_end = (state == S_OFF) && (cnt == 7) && (plane == 6) && (row == 31);

    always @(posedge clk) begin
        cnt <= cnt + 1'b1;
        case (state)
            S_SHIFT: begin
                hub_clk <= cnt[1];
                if (cnt == 8'd255) begin state <= S_BLANK; cnt <= 0; end
            end
            S_BLANK: begin
                hub_clk <= 0;
                if (cnt == 3) addr <= row;
                if (cnt == 7) begin state <= S_LATCH; cnt <= 0; end
            end
            S_LATCH: begin
                hub_lat <= 1;
                if (cnt == 3) begin state <= S_WAIT; cnt <= 0; end
            end
            S_WAIT: begin
                hub_lat <= 0;
                if (cnt == 3) begin state <= S_SHOW; cnt <= 0; end
            end
            S_SHOW: begin
                hub_oe <= 0;
                if (cnt == on_time - 1'b1) begin state <= S_OFF; cnt <= 0; end
            end
            S_OFF: begin
                hub_oe <= 1;
                if (cnt == 7) begin
                    if (plane == 6) begin plane <= 0; row <= row + 1'b1; end
                    else plane <= plane + 1'b1;
                    state <= S_SHIFT; cnt <= 0;
                end
            end
            default: begin state <= S_SHIFT; cnt <= 0; hub_oe <= 1; end
        endcase
    end
endmodule

module cam_ctrl (
    input  wire clk,
    input  wire test_bars,
    output wire cam_pwd,
    output reg  cam_rst = 1'b0,
    output reg  cam_scl = 1'b1,
    inout  wire cam_sda,
    output reg  ready,
    output reg  no_answer,
    output reg  bad_id
);
    parameter TICK_DIV = 625, T_PWD = 800, T_RST = 800, T_BOOT = 4000, T_PAUSE = 40000, T_SETTLE = 24000;

    reg [15:0] div = 0;
    wire tick = (div == TICK_DIV - 1);
    always @(posedge clk) div <= tick ? 16'd0 : div + 16'd1;

    reg sda_low = 0;
    assign cam_sda = sda_low ? 1'b0 : 1'bz;
    reg sda_s1 = 1, sda_s = 1;
    always @(posedge clk) begin sda_s1 <= cam_sda; sda_s <= sda_s1; end

    reg pwd_on = 1'b1;
    reg pwd_active = 1'b1;
    assign cam_pwd = pwd_active ? pwd_on : ~pwd_on;

    localparam OP_START = 2'd0, OP_WRITE = 2'd1, OP_READ = 2'd2, OP_STOP = 2'd3;
    reg       second = 0;
    reg       writing = 0;
    reg       update = 0;
    reg       bars = 0;
    reg       key1 = 0, key2 = 0;
    always @(posedge clk) begin key1 <= test_bars; key2 <= key1; end
    reg [7:0] index = 0;
    wire [23:0] rom;
    cam_regs rom_i (.index(index), .data(rom));
    wire [23:0] cur = update ? {16'h503D, bars, 7'd0} : rom;
    reg [3:0] step = 0;
    reg [1:0] op;
    reg [7:0] wbyte;
    always @(*) begin
        wbyte = 8'hFF;
        if (writing) case (step)
            4'd0:    op = OP_START;
            4'd1:    begin op = OP_WRITE; wbyte = 8'h78; end
            4'd2:    begin op = OP_WRITE; wbyte = cur[23:16]; end
            4'd3:    begin op = OP_WRITE; wbyte = cur[15:8]; end
            4'd4:    begin op = OP_WRITE; wbyte = cur[7:0]; end
            default: op = OP_STOP;
        endcase else case (step)
            4'd0:    op = OP_START;
            4'd1:    begin op = OP_WRITE; wbyte = 8'h78; end
            4'd2:    begin op = OP_WRITE; wbyte = 8'h30; end
            4'd3:    begin op = OP_WRITE; wbyte = second ? 8'h0B : 8'h0A; end
            4'd4:    op = OP_STOP;
            4'd5:    op = OP_START;
            4'd6:    begin op = OP_WRITE; wbyte = 8'h79; end
            4'd7:    op = OP_READ;
            default: op = OP_STOP;
        endcase
    end

    localparam M_PWD = 3'd0, M_RST = 3'd1, M_BOOT = 3'd2, M_BUS = 3'd3, M_PAUSE = 3'd4,
               M_SETTLE = 3'd5, M_RUN = 3'd6;
    reg [2:0]  mode = M_PWD;
    reg [16:0] wcnt = 0;
    reg [1:0]  ph = 0;
    reg [3:0]  bitn = 0;
    reg [15:0] id = 0;
    reg        nack = 0;
    initial begin ready = 0; no_answer = 0; bad_id = 0; end

    always @(posedge clk) if (tick) begin
        case (mode)
            M_PWD: begin
                pwd_active <= 1; cam_rst <= 0; cam_scl <= 1; sda_low <= 0;
                if (wcnt == T_PWD) begin wcnt <= 0; pwd_active <= 0; mode <= M_RST; end
                else wcnt <= wcnt + 1;
            end
            M_RST:
                if (wcnt == T_RST) begin wcnt <= 0; cam_rst <= 1; mode <= M_BOOT; end
                else wcnt <= wcnt + 1;
            M_BOOT:
                if (wcnt == T_BOOT) begin
                    wcnt <= 0; step <= 0; second <= 0; ph <= 0; bitn <= 0; nack <= 0;
                    writing <= 0; update <= 0; index <= 0; mode <= M_BUS;
                end else wcnt <= wcnt + 1;
            M_BUS: begin
                ph <= ph + 1;
                case (op)
                    OP_START: case (ph)
                        2'd0: sda_low <= 0;
                        2'd1: cam_scl <= 1;
                        2'd2: sda_low <= 1;
                        2'd3: begin cam_scl <= 0; step <= step + 1; end
                    endcase
                    OP_WRITE, OP_READ: case (ph)
                        2'd0: sda_low <= (op == OP_WRITE && bitn < 8) ? ~wbyte[3'd7 - bitn[2:0]] : 1'b0;
                        2'd1: cam_scl <= 1;
                        2'd2: begin
                            if (op == OP_READ && bitn < 8) id <= {id[14:0], sda_s};
                            if (op == OP_WRITE && bitn == 8 && sda_s) nack <= 1;
                        end
                        2'd3: begin
                            cam_scl <= 0;
                            if (bitn == 8) begin bitn <= 0; step <= step + 1; end
                            else bitn <= bitn + 1;
                        end
                    endcase
                    OP_STOP: case (ph)
                        2'd0: sda_low <= 1;
                        2'd1: cam_scl <= 1;
                        2'd2: sda_low <= 0;
                        2'd3: if (writing) begin
                                  step <= 0;
                                  if (nack) begin no_answer <= 1; ready <= 0; mode <= M_PAUSE; end
                                  else if (update) mode <= M_RUN;
                                  else if (index == 8'd247) mode <= M_SETTLE;
                                  else index <= index + 1;
                              end
                              else if (step == 4) step <= 5;
                              else if (!second) begin second <= 1; step <= 0; end
                              else begin
                                  no_answer <= nack;
                                  bad_id    <= !nack && id != 16'h5640;
                                  if (nack || id != 16'h5640) mode <= M_PAUSE;
                                  else begin writing <= 1; step <= 0; index <= 0; end
                              end
                    endcase
                endcase
            end
            M_SETTLE:
                if (wcnt == T_SETTLE) begin wcnt <= 0; ready <= 1; mode <= M_RUN; end
                else wcnt <= wcnt + 1;
            M_RUN:
                if (key2 != bars) begin
                    bars <= key2; update <= 1; step <= 0; ph <= 0; bitn <= 0; nack <= 0; mode <= M_BUS;
                end
            M_PAUSE:
                if (wcnt == T_PAUSE) begin
                    wcnt <= 0;
                    if (no_answer) pwd_on <= ~pwd_on;
                    pwd_active <= 1; bars <= 0; mode <= M_PWD;
                end else wcnt <= wcnt + 1;
            default: mode <= M_PWD;
        endcase
    end
endmodule
