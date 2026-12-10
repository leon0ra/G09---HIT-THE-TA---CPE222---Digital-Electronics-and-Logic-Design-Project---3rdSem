`timescale 1ns / 1ps

module seven_seg_controller (
    input  wire       clk,      // 100 MHz system clock
    input  wire       rst,      // Active-high reset
    input  wire [6:0] score_p1, // 0..99
    input  wire [6:0] score_p2, // 0..99
    input  wire [6:0] time_sec, // 0..90
    output reg  [7:0] an,       // Active-low digit enable
    output reg  [6:0] seg       // Active-low segments: SEG[6]=CA .. SEG[0]=CG
);
    wire [3:0] p1_tens = (score_p1 / 7'd10) % 4'd10;
    wire [3:0] p1_ones = score_p1 % 7'd10;
    wire [3:0] p2_tens = (score_p2 / 7'd10) % 4'd10;
    wire [3:0] p2_ones = score_p2 % 7'd10;

    // 7 adjacent digits on AN[6:0] (AN[7] turned off):
    // AN[6:5] = P1 (2 digits), AN[4:2] = M:SS (3 digits), AN[1:0] = P2 (2 digits)
    wire [3:0] min_ones = (time_sec / 7'd60) % 4'd10;
    wire [6:0] sec_rem  = time_sec % 7'd60;
    wire [3:0] sec_tens = (sec_rem / 7'd10) % 4'd10;
    wire [3:0] sec_ones = sec_rem % 7'd10;

    reg [19:0] refresh_cnt = 20'd0;
    always @(posedge clk or posedge rst) begin
        if (rst)
            refresh_cnt <= 20'd0;
        else
            refresh_cnt <= refresh_cnt + 20'd1;
    end

    wire [2:0] digit_sel = refresh_cnt[19:17];
    reg  [3:0] bcd_val;

    always @(*) begin
        an      = 8'b1111_1111;
        bcd_val = 4'd15;

        case (digit_sel)
            3'd7: begin an = 8'b1111_1111; bcd_val = 4'd15;    end // Leftmost digit OFF
            3'd6: begin an = 8'b1011_1111; bcd_val = p1_tens;  end
            3'd5: begin an = 8'b1101_1111; bcd_val = p1_ones;  end
            3'd4: begin an = 8'b1110_1111; bcd_val = min_ones; end
            3'd3: begin an = 8'b1111_0111; bcd_val = sec_tens; end
            3'd2: begin an = 8'b1111_1011; bcd_val = sec_ones; end
            3'd1: begin an = 8'b1111_1101; bcd_val = p2_tens;  end
            3'd0: begin an = 8'b1111_1110; bcd_val = p2_ones;  end
            default: begin
                an      = 8'b1111_1111;
                bcd_val = 4'd15;
            end
        endcase
    end

    always @(*) begin
        case (bcd_val)
            4'd0:    seg = 7'b000_0001;
            4'd1:    seg = 7'b100_1111;
            4'd2:    seg = 7'b001_0010;
            4'd3:    seg = 7'b000_0110;
            4'd4:    seg = 7'b100_1100;
            4'd5:    seg = 7'b010_0100;
            4'd6:    seg = 7'b010_0000;
            4'd7:    seg = 7'b000_1111;
            4'd8:    seg = 7'b000_0000;
            4'd9:    seg = 7'b000_0100;
            default: seg = 7'b111_1111;
        endcase
    end
endmodule