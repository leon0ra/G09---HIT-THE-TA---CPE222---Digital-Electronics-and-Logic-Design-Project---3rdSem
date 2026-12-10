`timescale 1ns / 1ps

// Renders sprite from ROM within bounding box [origin_x, origin_y]
module sprite_renderer #(
    parameter         MEM_FILE         = "sprite.mem",
    parameter integer WIDTH            = 32,
    parameter integer HEIGHT           = 32,
    parameter integer FRAMES           = 1,
    parameter integer DATA_W           = 12,
    parameter [11:0]  TRANSPARENT_RGB  = 12'hF0F,
    parameter         USE_TRANSPARENCY = 1'b1
)(
    input  wire                     clk,
    input  wire                     enable,
    input  wire [9:0]               pixel_x,
    input  wire [9:0]               pixel_y,
    input  wire [9:0]               origin_x,
    input  wire [9:0]               origin_y,
    input  wire [((FRAMES > 1) ? $clog2(FRAMES) : 1)-1:0] frame_idx,
    output wire [DATA_W-1:0]        rgb,
    output wire                     pixel_on
);

    localparam integer DX_W = (WIDTH  > 1) ? $clog2(WIDTH)  : 1;
    localparam integer DY_W = (HEIGHT > 1) ? $clog2(HEIGHT) : 1;

    wire [9:0] rel_x = pixel_x - origin_x;
    wire [9:0] rel_y = pixel_y - origin_y;

    wire in_box = enable &&
                  (pixel_x >= origin_x) && (rel_x < WIDTH[9:0]) &&
                  (pixel_y >= origin_y) && (rel_y < HEIGHT[9:0]);

    wire [DX_W-1:0] dx = rel_x[DX_W-1:0];
    wire [DY_W-1:0] dy = rel_y[DY_W-1:0];

    sprite_rom #(
        .MEM_FILE         (MEM_FILE),
        .WIDTH            (WIDTH),
        .HEIGHT           (HEIGHT),
        .FRAMES           (FRAMES),
        .DATA_W           (DATA_W),
        .TRANSPARENT_RGB  (TRANSPARENT_RGB),
        .USE_TRANSPARENCY (USE_TRANSPARENCY)
    ) u_rom (
        .clk       (clk),
        .in_bounds (in_box),
        .dx        (dx),
        .dy        (dy),
        .frame_idx (frame_idx),
        .rgb       (rgb),
        .pixel_on  (pixel_on)
    );

endmodule