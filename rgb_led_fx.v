`timescale 1ns / 1ps

module rgb_led_fx #(
    parameter FLASH_CYCLES = 20_000_000 // ~0.2s at 100MHz clock
)(
    input  wire clk,
    input  wire rst,
    input  wire hit_event,
    input  wire goal_event,
    output wire led16_b,
    output wire led17_r
);
    reg [24:0] hit_cnt  = 25'd0;
    reg [24:0] goal_cnt = 25'd0;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            hit_cnt  <= 25'd0;
            goal_cnt <= 25'd0;
        end else begin
            if (hit_event)          hit_cnt  <= FLASH_CYCLES;
            else if (hit_cnt > 0)   hit_cnt  <= hit_cnt - 25'd1;

            if (goal_event)         goal_cnt <= FLASH_CYCLES;
            else if (goal_cnt > 0)  goal_cnt <= goal_cnt - 25'd1;
        end
    end

    assign led16_b = (hit_cnt  > 25'd0);
    assign led17_r = (goal_cnt > 25'd0);
endmodule