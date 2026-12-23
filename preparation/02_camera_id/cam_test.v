module top (
    input  wire clk,
    output wire hub_r1, hub_g1, hub_b1,
    output wire hub_r2, hub_g2, hub_b2,
    output wire hub_a, hub_b, hub_c, hub_d, hub_e,
    output wire hub_clk, hub_lat, hub_oe,
    output reg  cam_xclk = 1'b0,
    output wire cam_pwd,
    output reg  cam_rst  = 1'b0,
    output reg  cam_scl  = 1'b1,
    inout  wire cam_sda
);
    parameter TICK_DIV = 625;
    parameter T_PWD    = 800;
    parameter T_RST    = 800;
    parameter T_BOOT   = 4000;
    parameter T_PAUSE  = 40000;

    always @(posedge clk) cam_xclk <= ~cam_xclk;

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
    reg [3:0] step = 0;
    reg [1:0] op;
    reg [7:0] wbyte;
    always @(*) begin
        wbyte = 8'hFF;
        case (step)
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

    localparam M_PWD = 3'd0, M_RST = 3'd1, M_BOOT = 3'd2, M_BUS = 3'd3, M_PAUSE = 3'd4;
    reg [2:0]  mode = M_PWD;
    reg [16:0] wcnt = 0;
    reg [1:0]  ph = 0;
    reg [3:0]  bitn = 0;
    reg [15:0] id = 0;
    reg        nack = 0;
    reg [2:0]  rgb = 3'b001;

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
                    wcnt <= 0; step <= 0; second <= 0; ph <= 0; bitn <= 0; nack <= 0; mode <= M_BUS;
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
                        2'd3: if (step == 4) step <= 5;
                              else if (!second) begin second <= 1; step <= 0; end
                              else begin
                                  mode <= M_PAUSE;
                                  if (nack)                rgb <= 3'b100;
                                  else if (id == 16'h5640) rgb <= 3'b010;
                                  else                     rgb <= 3'b110;
                              end
                    endcase
                endcase
            end
            M_PAUSE:
                if (wcnt == T_PAUSE) begin
                    wcnt <= 0;
                    if (nack) begin pwd_on <= ~pwd_on; pwd_active <= 1; mode <= M_PWD; end
                    else mode <= M_BOOT;
                end else wcnt <= wcnt + 1;
            default: mode <= M_PWD;
        endcase
    end

    assign {hub_r1, hub_g1, hub_b1} = rgb;
    assign {hub_r2, hub_g2, hub_b2} = rgb;

    hub75_scan scan (.clk(clk), .addr_out({hub_e, hub_d, hub_c, hub_b, hub_a}),
                     .hub_clk(hub_clk), .hub_lat(hub_lat), .hub_oe(hub_oe));
endmodule

module hub75_scan (
    input  wire clk,
    output wire [4:0] addr_out,
    output reg  hub_clk = 1'b0,
    output reg  hub_lat = 1'b0,
    output reg  hub_oe  = 1'b1
);
    localparam ON_TIME = 24;

    localparam S_SHIFT = 3'd0, S_BLANK = 3'd1, S_LATCH = 3'd2,
               S_WAIT  = 3'd3, S_SHOW  = 3'd4, S_OFF   = 3'd5;

    reg [2:0] state = S_SHIFT;
    reg [7:0] cnt   = 0;
    reg [4:0] row   = 0;
    reg [4:0] addr  = 0;

    assign addr_out = addr;

    always @(posedge clk) begin
        cnt <= cnt + 1;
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
                if (cnt == ON_TIME - 1) begin state <= S_OFF; cnt <= 0; end
            end
            S_OFF: begin
                hub_oe <= 1;
                if (cnt == 7) begin
                    row   <= row + 1;
                    state <= S_SHIFT;
                    cnt   <= 0;
                end
            end
            default: begin state <= S_SHIFT; cnt <= 0; hub_oe <= 1; end
        endcase
    end
endmodule
