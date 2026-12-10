`timescale 1ns / 1ps

module input_debouncer #(
    parameter DEBOUNCE_LIMIT = 1_000_000 // ~10ms at 100MHz clock
)(
    input  wire clk,
    input  wire raw_in,
    output reg  clean_out = 1'b0
);
    reg [19:0] count  = 20'd0;
    reg        sync_0 = 1'b0;
    reg        sync_1 = 1'b0;

    always @(posedge clk) begin
        // Two-stage flip-flop synchronizer to prevent metastability
        sync_0 <= raw_in;
        sync_1 <= sync_0;

        if (sync_1 == clean_out) begin
            count <= 20'd0;
        end else begin
            count <= count + 20'd1;
            if (count >= DEBOUNCE_LIMIT) begin
                clean_out <= sync_1;
                count     <= 20'd0;
            end
        end
    end
endmodule