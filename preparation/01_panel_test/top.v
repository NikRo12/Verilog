module top (
    input  wire clk,
    output wire hub_r1, hub_g1, hub_b1,
    output wire hub_r2, hub_g2, hub_b2,
    output wire hub_a, hub_b, hub_c, hub_d, hub_e,
    output reg  hub_clk = 1'b0,
    output reg  hub_lat = 1'b0,
    output reg  hub_oe  = 1'b1
);
    localparam ON_TIME     = 32;
    localparam COLOR_TICKS = 100_000_000;

    reg [26:0] timer = 0;
    reg [1:0]  color = 0;
    always @(posedge clk) begin
        if (timer == COLOR_TICKS - 1) begin
            timer <= 0;
            color <= (color == 2) ? 2'd0 : color + 2'd1;
        end else
            timer <= timer + 1;
    end

    assign hub_r1 = (color == 0);
    assign hub_g1 = (color == 1);
    assign hub_b1 = (color == 2);
    assign hub_r2 = hub_r1;
    assign hub_g2 = hub_g1;
    assign hub_b2 = hub_b1;

    localparam S_SHIFT = 3'd0, S_BLANK = 3'd1, S_LATCH = 3'd2,
               S_WAIT  = 3'd3, S_SHOW  = 3'd4, S_OFF   = 3'd5;

    reg [2:0] state = S_SHIFT;
    reg [7:0] cnt   = 0;
    reg [4:0] row   = 0;
    reg [4:0] addr  = 0;

    assign {hub_e, hub_d, hub_c, hub_b, hub_a} = addr;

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
