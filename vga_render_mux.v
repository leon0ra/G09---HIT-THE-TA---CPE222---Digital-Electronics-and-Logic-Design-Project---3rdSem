`timescale 1ns / 1ps

// Includes basic game rendering
// Multiplexed values as sample here
// Add your game logic here ^^
module vga_render_mux #(
    parameter [11:0] FALLBACK_BG_COLOR = 12'h012,
    parameter [11:0] OBS_COLOR         = 12'hA33,
    parameter [11:0] SCORE_COLOR       = 12'h0F0,
    parameter [11:0] START_COLOR       = 12'h0AF,
    parameter [11:0] PAUSED_COLOR      = 12'hFA0,
    parameter [11:0] GAMEOVER_COLOR    = 12'hF22
)(
    input  wire        video_on,
    input  wire [9:0]  pixel_x,
    input  wire [9:0]  pixel_y,

    input  wire [1:0]  game_state,     
    input  wire [6:0]  score_p1,
    input  wire [6:0]  score_p2,

    input  wire        obs_active,
    input  wire [9:0]  obs_x,
    input  wire [9:0]  obs_y,
    input  wire [9:0]  obs_w,
    input  wire [9:0]  obs_h,

    input  wire        ui_overlay_on,
    input  wire [11:0] ui_overlay_rgb,

    input  wire        score_digit_on,
    input  wire [11:0] score_digit_rgb,

    input  wire        user_on,
    input  wire [11:0] user_rgb,

    input  wire        powerup_on,
    input  wire [11:0] powerup_rgb,

    input  wire        paddle_on,
    input  wire [11:0] paddle_rgb,

    input  wire        bg_on,
    input  wire [11:0] bg_rgb,

    output reg  [11:0] rgb_out
);

    localparam [1:0] ST_START     = 2'd0;
    localparam [1:0] ST_PLAYING   = 2'd1;
    localparam [1:0] ST_PAUSED    = 2'd2;
    localparam [1:0] ST_GAME_OVER = 2'd3;

    // Disable placeholder center box so it does not cover TA / start screen
    wire        logic_ui_box = 1'b0;
    wire        ui_active    = ui_overlay_on || logic_ui_box;
    wire [11:0] ui_final     = ui_overlay_rgb;

    // Disable placeholder score bar so it does not cover top area
    wire        logic_score_box = 1'b0;
    wire        score_active    = score_digit_on || logic_score_box;
    wire [11:0] score_final     = score_digit_on ? score_digit_rgb : SCORE_COLOR;

    // TA face & Power-up sprites
    wire        entity_on  = user_on || powerup_on;
    wire [11:0] entity_rgb = user_on ? user_rgb : powerup_rgb;

    wire obs_hit = obs_active &&
                   (pixel_x >= obs_x) && (pixel_x < (obs_x + obs_w)) &&
                   (pixel_y >= obs_y) && (pixel_y < (obs_y + obs_h));

    wire [11:0] bg_final = bg_on ? bg_rgb : FALLBACK_BG_COLOR;

    always @(*) begin
        if (!video_on) begin
            rgb_out = 12'h000;
        end else if (ui_active) begin
            rgb_out = ui_final;
        end else if (score_active) begin
            rgb_out = score_final;
        end else if (entity_on) begin
            rgb_out = entity_rgb;
        end else if (paddle_on) begin
            rgb_out = paddle_rgb;
        end else if (obs_hit) begin
            rgb_out = OBS_COLOR;
        end else begin
            rgb_out = bg_final;
        end
    end

endmodule