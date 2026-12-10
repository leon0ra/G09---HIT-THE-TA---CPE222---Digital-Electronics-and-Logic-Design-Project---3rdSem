`timescale 1ns / 1ps

module vga_sync (
    input  wire        p_clk,
    input  wire        reset,    // Active high
    output wire        hsync,    // Active low
    output wire        vsync,    // Active low
    output wire        video_on, // Active high
    output wire [9:0]  x,
    output wire [9:0]  y
);

    localparam H_VISIBLE = 640;
    localparam H_FP      = 16;   
    localparam H_SYNC    = 96;   
    localparam H_BP      = 48;   
    localparam H_TOTAL   = H_VISIBLE + H_FP + H_SYNC + H_BP; 

    localparam V_VISIBLE = 480;
    localparam V_FP      = 10;  
    localparam V_SYNC    = 2;    
    localparam V_BP      = 33;   
    localparam V_TOTAL   = V_VISIBLE + V_FP + V_SYNC + V_BP; 

    reg [9:0] h_count = 10'd0;
    reg [9:0] v_count = 10'd0;

    wire h_end = (h_count == H_TOTAL - 1);
    wire v_end = (v_count == V_TOTAL - 1);

    always @(posedge p_clk) begin
        if (reset) begin
            h_count <= 10'd0;
            v_count <= 10'd0;
        end else if (h_end) begin
            h_count <= 10'd0;
            if (v_end)
                v_count <= 10'd0;
            else
                v_count <= v_count + 10'd1;
        end else begin
            h_count <= h_count + 10'd1;
        end
    end

    assign hsync = ~((h_count >= (H_VISIBLE + H_FP)) &&
                     (h_count <  (H_VISIBLE + H_FP + H_SYNC)));

    assign vsync = ~((v_count >= (V_VISIBLE + V_FP)) &&
                     (v_count <  (V_VISIBLE + V_FP + V_SYNC)));

    assign video_on = (h_count < H_VISIBLE) && (v_count < V_VISIBLE);

    assign x = h_count;
    assign y = v_count;

endmodule