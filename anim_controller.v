`timescale 1ns / 1ps

module anim_controller #(
    parameter integer FRAMES          = 4,
    parameter integer FRAMES_PER_STEP = 10  
)(
    input  wire                      clk,
    input  wire                      reset,
    input  wire                      enable,
    input  wire                      vsync,
    output reg  [$clog2(FRAMES)-1:0] frame_idx
);

    localparam integer FRM_W = (FRAMES > 1) ? $clog2(FRAMES) : 1;

    reg        vsync_prev;
    reg [15:0] vsync_divider;

    wire vsync_tick = vsync_prev && !vsync;

    always @(posedge clk) begin
        if (reset) begin
            vsync_prev    <= 1'b1;
            vsync_divider <= 16'd0;
            frame_idx     <= {FRM_W{1'b0}};
        end else begin
            vsync_prev <= vsync;

            if (!enable || (FRAMES <= 1)) begin
                vsync_divider <= 16'd0;
                frame_idx     <= {FRM_W{1'b0}};
            end else if (vsync_tick) begin
                if (vsync_divider >= (FRAMES_PER_STEP - 1)) begin
                    vsync_divider <= 16'd0;
                    if (frame_idx >= (FRAMES - 1))
                        frame_idx <= {FRM_W{1'b0}};
                    else
                        frame_idx <= frame_idx + {{(FRM_W-1){1'b0}}, 1'b1};
                end else begin
                    vsync_divider <= vsync_divider + 16'd1;
                end
            end
        end
    end

endmodule