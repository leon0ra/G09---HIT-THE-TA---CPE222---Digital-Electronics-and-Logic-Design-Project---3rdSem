`timescale 1ns / 1ps

// Drives a 25 MHz clock net through a Xilinx 7-series BUFGCE.
// If timing analysis checks clk_25mhz directly, add a matching
// create_generated_clock constraint in your .xdc file.
module clk_div (
    input  wire CLK_100MHz,
    output wire clk_25mhz
);

    reg  [1:0] count = 2'd0;
    wire       ce_25mhz;

    always @(posedge CLK_100MHz) begin
        count <= count + 2'd1;
    end

    assign ce_25mhz = (count == 2'd3);

    BUFGCE #(
        .CE_TYPE("SYNC")
    ) u_bufgce_25m (
        .O  (clk_25mhz),
        .CE (ce_25mhz),
        .I  (CLK_100MHz)
    );

endmodule