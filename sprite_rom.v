module sprite_rom #(
    parameter         MEM_FILE         = "sprite.mem",
    parameter integer WIDTH            = 32,
    parameter integer HEIGHT           = 32,
    parameter integer FRAMES           = 1,
    parameter integer DATA_W           = 12,
    parameter [11:0]  TRANSPARENT_RGB  = 12'hF0F,
    parameter         USE_TRANSPARENCY = 1'b1
)(
    input  wire                                        clk,
    input  wire                                        in_bounds,
    input  wire [((WIDTH  > 1) ? $clog2(WIDTH)  : 1)-1:0] dx,
    input  wire [((HEIGHT > 1) ? $clog2(HEIGHT) : 1)-1:0] dy,
    input  wire [((FRAMES > 1) ? $clog2(FRAMES) : 1)-1:0] frame_idx,
    output reg  [DATA_W-1:0]                           rgb,
    output reg                                         pixel_on
);

    localparam integer FRAME_PIXELS = WIDTH * HEIGHT;
    localparam integer TOTAL_DEPTH  = FRAME_PIXELS * FRAMES;
    localparam integer ADDR_W       = (TOTAL_DEPTH > 1) ? $clog2(TOTAL_DEPTH) : 1;

    // Infer Block RAM (especially important for the 640x480 bg.mem)
    (* rom_style = "block" *) reg [DATA_W-1:0] rom [0:TOTAL_DEPTH-1];

    initial begin
        $readmemh(MEM_FILE, rom);
    end

    // Flatten (frame_idx, dy, dx) into a linear 1D ROM address
    wire [ADDR_W-1:0] addr = (frame_idx * FRAME_PIXELS) + (dy * WIDTH) + dx;

    // Synchronous read: 1 clock cycle latency matching x_q, y_q, video_on_q
    reg [DATA_W-1:0] rom_data;
    reg              in_bounds_q;

    always @(posedge clk) begin
        rom_data    <= rom[addr];
        in_bounds_q <= in_bounds;
    end

    // Transparency check aligned with the 1-cycle delayed ROM output
    wire is_transparent = USE_TRANSPARENCY && (rom_data == TRANSPARENT_RGB[DATA_W-1:0]);

    always @(*) begin
        rgb      = rom_data;
        pixel_on = in_bounds_q && !is_transparent;
    end

endmodule