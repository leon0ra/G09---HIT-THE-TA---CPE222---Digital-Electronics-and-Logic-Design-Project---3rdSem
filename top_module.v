`timescale 1ns / 1ps

module top_module(
    input  wire       CLK_100MHz,
    input  wire       BTNC,
    input  wire       BTNU,
    input  wire       BTND,
    input  wire       BTNL,
    input  wire       BTNR,
    input  wire       SW0,
    input  wire       PS2_CLK,
    input  wire       PS2_DATA,
    output wire [3:0] VGA_R,
    output wire [3:0] VGA_G,
    output wire [3:0] VGA_B,
    output wire       VGA_HS,
    output wire       VGA_VS,
    output wire [7:0] AN,
    output wire [6:0] SEG,
    output wire       LED16_B,
    output wire       LED17_R
);

    // 1. Debounced Reset, Board Buttons & Pixel Clock (25 MHz)
    wire sys_rst;
    input_debouncer #(
        .DEBOUNCE_LIMIT (1_000_000) // ~10ms at 100MHz
    ) u_btn_rst_debouncer (
        .clk       (CLK_100MHz),
        .raw_in    (BTNC),
        .clean_out (sys_rst)
    );

    wire btnu_clean, btnd_clean, btnl_clean, btnr_clean;
    input_debouncer #(.DEBOUNCE_LIMIT(1_000_000)) u_btnu_db (.clk(CLK_100MHz), .raw_in(BTNU), .clean_out(btnu_clean));
    input_debouncer #(.DEBOUNCE_LIMIT(1_000_000)) u_btnd_db (.clk(CLK_100MHz), .raw_in(BTND), .clean_out(btnd_clean));
    input_debouncer #(.DEBOUNCE_LIMIT(1_000_000)) u_btnl_db (.clk(CLK_100MHz), .raw_in(BTNL), .clean_out(btnl_clean));
    input_debouncer #(.DEBOUNCE_LIMIT(1_000_000)) u_btnr_db (.clk(CLK_100MHz), .raw_in(BTNR), .clean_out(btnr_clean));

    wire p_clk;
    clk_div u_clk_div (
        .CLK_100MHz (CLK_100MHz),
        .clk_25mhz  (p_clk)
    );

    // 2. VGA Sync & 60Hz Frame Tick (on VGA_VS falling edge)
    wire       video_on;
    wire [9:0] x;
    wire [9:0] y;

    vga_sync sync_inst (
        .p_clk    (p_clk),
        .reset    (sys_rst),
        .hsync    (VGA_HS),
        .vsync    (VGA_VS),
        .video_on (video_on),
        .x        (x),
        .y        (y)
    );

    reg vsync_prev_100m;
    always @(posedge CLK_100MHz or posedge sys_rst) begin
        if (sys_rst)
            vsync_prev_100m <= 1'b1;
        else
            vsync_prev_100m <= VGA_VS;
    end
    wire tick_60hz = vsync_prev_100m & ~VGA_VS;

    // 3. PS/2 Keyboard (W/S for P2, A/D for TA select, Space for Play/Pause)
    wire key_p1_up_unused, key_p1_down_unused;
    wire key_p2_up, key_p2_down;
    wire key_a_pulse, key_d_pulse, key_space_pulse;

    ps2_keyboard_ctrl u_ps2_kbd (
        .clk             (CLK_100MHz),
        .rst             (sys_rst),
        .ps2_clk         (PS2_CLK),
        .ps2_data        (PS2_DATA),
        .key_p1_up       (key_p1_up_unused),
        .key_p1_down     (key_p1_down_unused),
        .key_p2_up       (key_p2_up),
        .key_p2_down     (key_p2_down),
        .key_a_pulse     (key_a_pulse),
        .key_d_pulse     (key_d_pulse),
        .key_space_pulse (key_space_pulse)
    );

    wire [1:0] game_state;
    wire is_playing  = (game_state == 2'd1);
    wire is_start    = (game_state == 2'd0);
    wire is_gameover = (game_state == 2'd3);

    // Effect durations at 60Hz
    localparam integer DUR_3_5S_FRAMES = 210; // 3.5s for Resistor, Op Amp, Burned IC (210 frames @ 60Hz)
    localparam integer DUR_FLASH_FRAMES  = 42;  // ~0.7s for LED flash (42 frames @ 60Hz)

    reg [8:0] opamp_timer;
    reg       opamp_owner_p1;

    reg [8:0] invert_timer;
    reg       invert_owner_p1;

    reg [6:0] flash_timer;     // 42 frames (~0.7s)

    // Resistor: collector gives the OPPONENT a 3.5s shield preventing TA touch & scoring
    reg [8:0] shield_p1_timer; // Active on P1 when P2 touches Resistor
    reg [8:0] shield_p2_timer; // Active on P2 when P1 touches Resistor

    wire shield_p1_active = (shield_p1_timer != 9'd0);
    wire shield_p2_active = (shield_p2_timer != 9'd0);

    wire big_p1_active = (opamp_timer != 9'd0) && opamp_owner_p1;
    wire big_p2_active = (opamp_timer != 9'd0) && ~opamp_owner_p1;

    wire invert_p2_active = (invert_timer != 9'd0) && invert_owner_p1;
    wire invert_p1_active = (invert_timer != 9'd0) && ~invert_owner_p1;

    // P1 uses BTNU/BTND while playing; P2 uses W/S on keyboard
    wire raw_p1_up   = is_playing & btnu_clean;
    wire raw_p1_down = is_playing & btnd_clean;
    wire raw_p2_up   = key_p2_up;
    wire raw_p2_down = key_p2_down;

    wire p1_up_cmd   = invert_p1_active ? raw_p1_down : raw_p1_up;
    wire p1_down_cmd = invert_p1_active ? raw_p1_up   : raw_p1_down;
    wire p2_up_cmd   = invert_p2_active ? raw_p2_down : raw_p2_up;
    wire p2_down_cmd = invert_p2_active ? raw_p2_up   : raw_p2_down;

    wire sw0_clean;
    input_debouncer #(
        .DEBOUNCE_LIMIT (1_000_000)
    ) u_sw0_debouncer (
        .clk       (CLK_100MHz),
        .raw_in    (SW0),
        .clean_out (sw0_clean)
    );

    reg sw0_prev;
    always @(posedge CLK_100MHz or posedge sys_rst) begin
        if (sys_rst)
            sw0_prev <= 1'b0;
        else
            sw0_prev <= sw0_clean;
    end
    wire sw0_changed = sw0_clean ^ sw0_prev;

    reg run_enable;
    always @(posedge CLK_100MHz or posedge sys_rst) begin
        if (sys_rst)
            run_enable <= 1'b0;
        else if (sw0_changed)
            run_enable <= sw0_clean;
        else if (key_space_pulse)
            run_enable <= ~run_enable;
    end

    // 4. Core Game Engine FSM & Coffee +15s Countdown Extension (overflow-safe)
    localparam integer PADDLE_W          = 32;
    localparam integer PADDLE_H          = 96;
    localparam integer PADDLE_H_B        = 128;
    localparam integer P1_X              = 24;
    localparam integer P2_X              = 640 - 24 - PADDLE_W; // 584
    localparam integer BALL_S            = 48;   // Scaled display & hitbox size (from 32x32 ROM)
    localparam integer COFFEE_ADD_FRAMES = 900;  // +15s * 60Hz
    localparam integer MAX_COFFEE_FRAMES = 5400; // Cap bonus at 90s * 60Hz to prevent overflow

    wire [9:0] ball_x, ball_y;
    wire [9:0] p1_y, p2_y;
    wire [6:0] raw_score_p1, raw_score_p2;
    wire [6:0] fsm_time_sec;
    wire       hit_event, goal_event;

    reg [12:0] coffee_bonus_frames;
    reg        coffee_add_15_req;

    wire [13:0] coffee_after_add = {1'b0, coffee_bonus_frames} + COFFEE_ADD_FRAMES[12:0];
    wire        extra_time_active = (coffee_bonus_frames != 13'd0);

    always @(posedge CLK_100MHz or posedge sys_rst) begin
        if (sys_rst) begin
            coffee_bonus_frames <= 13'd0;
        end else if (is_start || is_gameover) begin
            coffee_bonus_frames <= 13'd0;
        end else begin
            if (coffee_add_15_req) begin
                if (coffee_after_add >= MAX_COFFEE_FRAMES[13:0])
                    coffee_bonus_frames <= MAX_COFFEE_FRAMES[12:0];
                else
                    coffee_bonus_frames <= coffee_after_add[12:0];
            end else if (tick_60hz && is_playing && run_enable && (coffee_bonus_frames != 13'd0)) begin
                coffee_bonus_frames <= coffee_bonus_frames - 13'd1;
            end
        end
    end

    wire [6:0] bonus_sec_rem = (coffee_bonus_frames + 13'd59) / 13'd60;
    wire [7:0] total_time_sec = {1'b0, fsm_time_sec} + {1'b0, bonus_sec_rem};
    wire [6:0] display_time_sec = (total_time_sec > 8'd99) ? 7'd99 : total_time_sec[6:0];

    game_engine_fsm #(
        .SCREEN_W (640),
        .SCREEN_H (480),
        .PADDLE_W (PADDLE_W),
        .PADDLE_H (PADDLE_H),
        .P1_X     (P1_X),
        .P2_X     (P2_X),
        .BALL_S   (BALL_S)
    ) u_game_fsm (
        .clk               (CLK_100MHz),
        .rst               (sys_rst),
        .tick_60hz         (tick_60hz),
        .run_enable        (run_enable),
        .extra_time_active (extra_time_active),
        .p1_up             (p1_up_cmd),
        .p1_down           (p1_down_cmd),
        .p2_up             (p2_up_cmd),
        .p2_down           (p2_down_cmd),
        .game_state        (game_state),
        .ball_x            (ball_x),
        .ball_y            (ball_y),
        .p1_y              (p1_y),
        .p2_y              (p2_y),
        .score_p1          (raw_score_p1),
        .score_p2          (raw_score_p2),
        .time_sec          (fsm_time_sec),
        .hit_event         (hit_event),
        .goal_event        (goal_event)
    );

    // Block scoring for the opponent side that received the Resistor shield
    reg  [6:0] score_p1_adj;
    reg  [6:0] score_p2_adj;
    reg  [6:0] prev_raw_p1;
    reg  [6:0] prev_raw_p2;

    always @(posedge CLK_100MHz or posedge sys_rst) begin
        if (sys_rst) begin
            score_p1_adj <= 7'd0;
            score_p2_adj <= 7'd0;
            prev_raw_p1  <= 7'd0;
            prev_raw_p2  <= 7'd0;
        end else if (is_start) begin
            score_p1_adj <= 7'd0;
            score_p2_adj <= 7'd0;
            prev_raw_p1  <= raw_score_p1;
            prev_raw_p2  <= raw_score_p2;
        end else begin
            if (raw_score_p1 != prev_raw_p1) begin
                prev_raw_p1 <= raw_score_p1;
                if (!shield_p1_active)
                    score_p1_adj <= score_p1_adj + (raw_score_p1 - prev_raw_p1);
            end
            if (raw_score_p2 != prev_raw_p2) begin
                prev_raw_p2 <= raw_score_p2;
                if (!shield_p2_active)
                    score_p2_adj <= score_p2_adj + (raw_score_p2 - prev_raw_p2);
            end
        end
    end

    // 5. Seven-Segment Display & RGB LED Effects
    seven_seg_controller u_7seg (
        .clk      (CLK_100MHz),
        .rst      (sys_rst),
        .score_p1 (score_p1_adj),
        .score_p2 (score_p2_adj),
        .time_sec (display_time_sec),
        .an       (AN),
        .seg      (SEG)
    );

    rgb_led_fx u_rgb_fx (
        .clk        (CLK_100MHz),
        .rst        (sys_rst),
        .hit_event  (hit_event),
        .goal_event (goal_event),
        .led16_b    (LED16_B),
        .led17_r    (LED17_R)
    );

    // 6. TA Selection (A/D keys + BTNL/BTNR) & Horizontal Power-Ups
    reg btnl_prev, btnr_prev;
    always @(posedge CLK_100MHz or posedge sys_rst) begin
        if (sys_rst) begin
            btnl_prev <= 1'b0;
            btnr_prev <= 1'b0;
        end else begin
            btnl_prev <= btnl_clean;
            btnr_prev <= btnr_clean;
        end
    end
    wire btnl_rise = btnl_clean & ~btnl_prev;
    wire btnr_rise = btnr_clean & ~btnr_prev;

    wire select_prev_ta = btnl_rise | key_a_pulse;
    wire select_next_ta = btnr_rise | key_d_pulse;

    reg [1:0] selected_ta;
    reg [1:0] expr_step;

    always @(posedge CLK_100MHz or posedge sys_rst) begin
        if (sys_rst) begin
            selected_ta <= 2'd0;
            expr_step   <= 2'd0;
        end else begin
            if (is_start || is_gameover) begin
                if (select_next_ta)
                    selected_ta <= (selected_ta == 2'd3) ? 2'd0 : (selected_ta + 2'd1);
                else if (select_prev_ta)
                    selected_ta <= (selected_ta == 2'd0) ? 2'd3 : (selected_ta - 2'd1);
                expr_step <= 2'd0;
            end else if (is_playing && (hit_event || goal_event)) begin
                expr_step <= (expr_step == 2'd2) ? 2'd0 : (expr_step + 2'd1);
            end
        end
    end

    reg [3:0] active_ta_sel;
    always @(*) begin
        active_ta_sel = 4'd1;
        case (selected_ta)
            2'd0: active_ta_sel = is_playing ? ((expr_step == 2'd1) ? 4'd2 : 4'd0) : 4'd1;
            2'd1: active_ta_sel = is_playing ? ((expr_step == 2'd1) ? 4'd5 : 4'd3) : 4'd4;
            2'd2: active_ta_sel = is_playing ? ((expr_step == 2'd1) ? 4'd8 : 4'd7) : 4'd6;
            2'd3: active_ta_sel = is_playing ? ((expr_step == 2'd1) ? 4'd11 : 4'd10) : 4'd9;
        endcase
    end

    reg [15:0] lfsr;
    always @(posedge CLK_100MHz or posedge sys_rst) begin
        if (sys_rst)
            lfsr <= 16'hACE1;
        else
            lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
    end

    // 5 Power-up sprites: ROM is 24x24, displayed at 32x32 (3/4 source scale)
    localparam integer PU_SRC_W  = 24;
    localparam integer PU_SRC_H  = 24;
    localparam integer PU_W      = 32;
    localparam integer PU_H      = 32;
    localparam integer PU_X_MIN  = P1_X;                   // 24
    localparam integer PU_X_MAX  = P2_X + PADDLE_W - PU_W; // 584
    localparam integer PU_HOR_VX = 3;

    reg       pu_spawned;
    reg [2:0] active_pu_sel;
    reg [9:0] pu_x;
    reg [9:0] pu_y;
    reg       pu_dir_x;
    reg [8:0] spawn_cooldown;

    wire [9:0] p1_h_cur = big_p1_active ? PADDLE_H_B[9:0] : PADDLE_H[9:0];
    wire [9:0] p2_h_cur = big_p2_active ? PADDLE_H_B[9:0] : PADDLE_H[9:0];

    wire hit_p1_pu = pu_spawned &&
                     (pu_x < (P1_X + PADDLE_W)) && ((pu_x + PU_W) > P1_X) &&
                     (pu_y < (p1_y + p1_h_cur)) && ((pu_y + PU_H) > p1_y);

    wire hit_p2_pu = pu_spawned &&
                     (pu_x < (P2_X + PADDLE_W)) && ((pu_x + PU_W) > P2_X) &&
                     (pu_y < (p2_y + p2_h_cur)) && ((pu_y + PU_H) > p2_y);

    wire [9:0] rand_pu_y = 10'd80 + {1'b0, (lfsr[15:7] % 9'd300)};

    always @(posedge CLK_100MHz or posedge sys_rst) begin
        if (sys_rst) begin
            pu_spawned        <= 1'b0;
            active_pu_sel     <= 3'd0;
            pu_x              <= 10'd304;
            pu_y              <= 10'd224;
            pu_dir_x          <= 1'b0;
            spawn_cooldown    <= 9'd60;
            opamp_timer       <= 9'd0;
            opamp_owner_p1    <= 1'b1;
            invert_timer      <= 9'd0;
            invert_owner_p1   <= 1'b1;
            flash_timer       <= 7'd0;
            shield_p1_timer   <= 9'd0;
            shield_p2_timer   <= 9'd0;
            coffee_add_15_req <= 1'b0;
        end else begin
            coffee_add_15_req <= 1'b0;

            if (tick_60hz && is_playing && run_enable) begin
                if (opamp_timer != 9'd0)
                    opamp_timer <= opamp_timer - 9'd1;
                if (invert_timer != 9'd0)
                    invert_timer <= invert_timer - 9'd1;
                if (flash_timer != 7'd0)
                    flash_timer <= flash_timer - 7'd1;
                if (shield_p1_timer != 9'd0)
                    shield_p1_timer <= shield_p1_timer - 9'd1;
                if (shield_p2_timer != 9'd0)
                    shield_p2_timer <= shield_p2_timer - 9'd1;

                if (!pu_spawned) begin
                    if (spawn_cooldown != 9'd0) begin
                        spawn_cooldown <= spawn_cooldown - 9'd1;
                    end else begin
                        active_pu_sel  <= (lfsr[2:0] >= 3'd5) ? (lfsr[2:0] - 3'd5) : lfsr[2:0];
                        pu_y           <= rand_pu_y;
                        pu_dir_x       <= lfsr[3];
                        pu_x           <= lfsr[3] ? PU_X_MAX[9:0] : PU_X_MIN[9:0];
                        pu_spawned     <= 1'b1;
                        spawn_cooldown <= 9'd180;
                    end
                end else begin
                    if (hit_p1_pu || hit_p2_pu) begin
                        pu_spawned <= 1'b0;

                        case (active_pu_sel)
                            3'd0: begin // Resistor: add 3.5s shield to the OPPONENT side
                                if (hit_p1_pu) shield_p2_timer <= DUR_3_5S_FRAMES[8:0];
                                else           shield_p1_timer <= DUR_3_5S_FRAMES[8:0];
                            end
                            3'd1: begin // LED: ~0.7s flash hiding TA sprite
                                flash_timer <= DUR_FLASH_FRAMES[6:0];
                            end
                            3'd2: begin // Coffee: +15s added to match countdown
                                coffee_add_15_req <= 1'b1;
                            end
                            3'd3: begin // Op Amp: 3.5s enlarged paddle for collector
                                opamp_owner_p1 <= hit_p1_pu;
                                opamp_timer    <= DUR_3_5S_FRAMES[8:0];
                            end
                            3'd4: begin // Burned IC: 3.5s inverted controls for opponent
                                invert_owner_p1 <= hit_p1_pu;
                                invert_timer    <= DUR_3_5S_FRAMES[8:0];
                            end
                            default: ;
                        endcase
                    end else begin
                        if (!pu_dir_x) begin
                            if ((pu_x + PU_HOR_VX) >= PU_X_MAX) begin
                                pu_x     <= PU_X_MAX[9:0];
                                pu_dir_x <= 1'b1;
                            end else begin
                                pu_x <= pu_x + PU_HOR_VX[9:0];
                            end
                        end else begin
                            if (pu_x <= (PU_X_MIN + PU_HOR_VX)) begin
                                pu_x     <= PU_X_MIN[9:0];
                                pu_dir_x <= 1'b0;
                            end else begin
                                pu_x <= pu_x - PU_HOR_VX[9:0];
                            end
                        end
                    end
                end
            end
        end
    end

    // Scale Coordinates (Shift-based to avoid combinational division)
    localparam integer TA_SRC_W = 32;
    localparam integer TA_SRC_H = 32;

    // Register cross-domain state and ball position onto p_clk
    reg [1:0] game_state_p;
    reg [9:0] ball_x_p, ball_y_p;
    always @(posedge p_clk) begin
        game_state_p <= game_state;
        ball_x_p     <= ball_x;
        ball_y_p     <= ball_y;
    end

    wire [9:0] as_logo_x = 10'd288;
    wire [9:0] as_logo_y = 10'd120;

    wire       ta_visible = (flash_timer == 7'd0);
    wire       ta_ball_en = ta_visible && ((game_state_p == 2'd0) || (game_state_p == 2'd1) || (game_state_p == 2'd2));
    wire [9:0] ta_x       = (game_state_p == 2'd0) ? 10'd296 : ball_x_p;
    wire [9:0] ta_y       = (game_state_p == 2'd0) ? 10'd216 : ball_y_p;

    wire       in_pu_disp = pu_spawned &&
                            (x >= pu_x) && (x < (pu_x + PU_W)) &&
                            (y >= pu_y) && (y < (pu_y + PU_H));

    // 32 -> 24 (ratio 3/4): (dx * 3) >> 2
    wire [9:0] pu_dx_raw = in_pu_disp ? (x - pu_x) : 10'd0;
    wire [9:0] pu_dy_raw = in_pu_disp ? (y - pu_y) : 10'd0;
    wire [9:0] pu_src_dx = ((pu_dx_raw * 10'd3) >> 2);
    wire [9:0] pu_src_dy = ((pu_dy_raw * 10'd3) >> 2);
    wire [9:0] pu_px_eff = in_pu_disp ? (pu_x + pu_src_dx) : 10'd0;
    wire [9:0] pu_py_eff = in_pu_disp ? (pu_y + pu_src_dy) : 10'd0;

    wire       in_ta_disp = ta_ball_en &&
                            (x >= ta_x) && (x < (ta_x + BALL_S)) &&
                            (y >= ta_y) && (y < (ta_y + BALL_S));

    // 48 -> 32 (ratio 2/3): shift approximation (dx * 21) >> 5
    wire [9:0] ta_dx_raw = in_ta_disp ? (x - ta_x) : 10'd0;
    wire [9:0] ta_dy_raw = in_ta_disp ? (y - ta_y) : 10'd0;
    wire [9:0] ta_src_dx = ((ta_dx_raw * 10'd21) >> 5);
    wire [9:0] ta_src_dy = ((ta_dy_raw * 10'd21) >> 5);
    wire [9:0] ta_px_eff = in_ta_disp ? (ta_x + ta_src_dx) : 10'd0;
    wire [9:0] ta_py_eff = in_ta_disp ? (ta_y + ta_src_dy) : 10'd0;

    // Long paddle full-height sprites (ROM 16x96 -> scaled to PADDLE_W x PADDLE_H_B)
    localparam integer LONG_SRC_W = 16;
    localparam integer LONG_SRC_H = 96;

    wire p1_long_vis = big_p1_active && (x >= P1_X) && (x < (P1_X + PADDLE_W)) &&
                       (y >= p1_y) && (y < (p1_y + PADDLE_H_B)) && (y < 10'd480);
    wire p2_long_vis = big_p2_active && (x >= P2_X) && (x < (P2_X + PADDLE_W)) &&
                       (y >= p2_y) && (y < (p2_y + PADDLE_H_B)) && (y < 10'd480);

    // Horizontal: PADDLE_W (32) -> LONG_SRC_W (16): >> 1
    // Vertical: PADDLE_H_B (128) -> LONG_SRC_H (96): (dy * 3) >> 2
    wire [9:0] p1_long_dx = p1_long_vis ? ((x - P1_X) >> 1) : 10'd0;
    wire [9:0] p1_long_dy = p1_long_vis ? (((y - p1_y) * 10'd3) >> 2) : 10'd0;
    wire [9:0] p1_long_px = p1_long_vis ? (P1_X[9:0] + p1_long_dx) : 10'd0;
    wire [9:0] p1_long_py = p1_long_vis ? (p1_y + p1_long_dy) : 10'd0;

    wire [9:0] p2_long_dx = p2_long_vis ? ((x - P2_X) >> 1) : 10'd0;
    wire [9:0] p2_long_dy = p2_long_vis ? (((y - p2_y) * 10'd3) >> 2) : 10'd0;
    wire [9:0] p2_long_px = p2_long_vis ? (P2_X[9:0] + p2_long_dx) : 10'd0;
    wire [9:0] p2_long_py = p2_long_vis ? (p2_y + p2_long_dy) : 10'd0;

    // Logo sprite (64x64)
    wire        as_logo_on;
    wire [11:0] as_logo_rgb;
    sprite_renderer #(
        .MEM_FILE         ("AS_Logo_64x64.mem"),
        .WIDTH            (64),
        .HEIGHT           (64),
        .FRAMES           (1),
        .USE_TRANSPARENCY (1'b1)
    ) u_as_logo_sprite (
        .clk       (p_clk),
        .enable    (game_state_p == 2'd0),
        .pixel_x   (x),
        .pixel_y   (y),
        .origin_x  (as_logo_x),
        .origin_y  (as_logo_y),
        .frame_idx (1'b0),
        .rgb       (as_logo_rgb),
        .pixel_on  (as_logo_on)
    );

    // Paddle sprites (32x96) - hidden while big paddle is active
    wire        as_paddle_p1_on;
    wire [11:0] as_paddle_p1_rgb;
    sprite_renderer #(
        .MEM_FILE         ("Paddle_P1_32x96.mem"),
        .WIDTH            (32),
        .HEIGHT           (96),
        .FRAMES           (1),
        .USE_TRANSPARENCY (1'b1)
    ) u_as_paddle_p1_sprite (
        .clk       (p_clk),
        .enable    (~big_p1_active),
        .pixel_x   (x),
        .pixel_y   (y),
        .origin_x  (P1_X[9:0]),
        .origin_y  (p1_y),
        .frame_idx (1'b0),
        .rgb       (as_paddle_p1_rgb),
        .pixel_on  (as_paddle_p1_on)
    );

    wire        as_paddle_p2_on;
    wire [11:0] as_paddle_p2_rgb;
    sprite_renderer #(
        .MEM_FILE         ("Paddle_P2_32x96.mem"),
        .WIDTH            (32),
        .HEIGHT           (96),
        .FRAMES           (1),
        .USE_TRANSPARENCY (1'b1)
    ) u_as_paddle_p2_sprite (
        .clk       (p_clk),
        .enable    (~big_p2_active),
        .pixel_x   (x),
        .pixel_y   (y),
        .origin_x  (P2_X[9:0]),
        .origin_y  (p2_y),
        .frame_idx (1'b0),
        .rgb       (as_paddle_p2_rgb),
        .pixel_on  (as_paddle_p2_on)
    );

    // Long paddle full-height sprites (ROM 16x96)
    wire        long_p1_on;
    wire [11:0] long_p1_rgb;
    sprite_renderer #(
        .MEM_FILE         ("Long_Paddle_P1 _16x96.mem"),
        .WIDTH            (LONG_SRC_W),
        .HEIGHT           (LONG_SRC_H),
        .FRAMES           (1),
        .USE_TRANSPARENCY (1'b1)
    ) u_long_paddle_p1_sprite (
        .clk       (p_clk),
        .enable    (p1_long_vis),
        .pixel_x   (p1_long_px),
        .pixel_y   (p1_long_py),
        .origin_x  (P1_X[9:0]),
        .origin_y  (p1_y),
        .frame_idx (1'b0),
        .rgb       (long_p1_rgb),
        .pixel_on  (long_p1_on)
    );

    wire        long_p2_on;
    wire [11:0] long_p2_rgb;
    sprite_renderer #(
        .MEM_FILE         ("Long_Paddle_P2_16x96.mem"),
        .WIDTH            (LONG_SRC_W),
        .HEIGHT           (LONG_SRC_H),
        .FRAMES           (1),
        .USE_TRANSPARENCY (1'b1)
    ) u_long_paddle_p2_sprite (
        .clk       (p_clk),
        .enable    (p2_long_vis),
        .pixel_x   (p2_long_px),
        .pixel_y   (p2_long_py),
        .origin_x  (P2_X[9:0]),
        .origin_y  (p2_y),
        .frame_idx (1'b0),
        .rgb       (long_p2_rgb),
        .pixel_on  (long_p2_on)
    );

    // 5 Power-up sprites (ROM 24x24, scaled to 32x32)
    wire        pu_burned_ic_on;
    wire [11:0] pu_burned_ic_rgb;
    sprite_renderer #(.MEM_FILE("PU_Burned_IC_24x24.mem"), .WIDTH(24), .HEIGHT(24), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_pu_burned_ic_sprite (.clk(p_clk), .enable(in_pu_disp && (active_pu_sel == 3'd4)), .pixel_x(pu_px_eff), .pixel_y(pu_py_eff), .origin_x(pu_x), .origin_y(pu_y), .frame_idx(1'b0), .rgb(pu_burned_ic_rgb), .pixel_on(pu_burned_ic_on));

    wire        pu_coffee_on;
    wire [11:0] pu_coffee_rgb;
    sprite_renderer #(.MEM_FILE("PU_Coffee_24x24.mem"), .WIDTH(24), .HEIGHT(24), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_pu_coffee_sprite (.clk(p_clk), .enable(in_pu_disp && (active_pu_sel == 3'd2)), .pixel_x(pu_px_eff), .pixel_y(pu_py_eff), .origin_x(pu_x), .origin_y(pu_y), .frame_idx(1'b0), .rgb(pu_coffee_rgb), .pixel_on(pu_coffee_on));

    wire        pu_led_on;
    wire [11:0] pu_led_rgb;
    sprite_renderer #(.MEM_FILE("PU_LED_24x24.mem"), .WIDTH(24), .HEIGHT(24), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_pu_led_sprite (.clk(p_clk), .enable(in_pu_disp && (active_pu_sel == 3'd1)), .pixel_x(pu_px_eff), .pixel_y(pu_py_eff), .origin_x(pu_x), .origin_y(pu_y), .frame_idx(1'b0), .rgb(pu_led_rgb), .pixel_on(pu_led_on));

    wire        pu_opamp_on;
    wire [11:0] pu_opamp_rgb;
    sprite_renderer #(.MEM_FILE("PU_OpAmp_24x24.mem"), .WIDTH(24), .HEIGHT(24), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_pu_opamp_sprite (.clk(p_clk), .enable(in_pu_disp && (active_pu_sel == 3'd3)), .pixel_x(pu_px_eff), .pixel_y(pu_py_eff), .origin_x(pu_x), .origin_y(pu_y), .frame_idx(1'b0), .rgb(pu_opamp_rgb), .pixel_on(pu_opamp_on));

    wire        pu_resistor_on;
    wire [11:0] pu_resistor_rgb;
    sprite_renderer #(.MEM_FILE("PU_Resistor_24x24.mem"), .WIDTH(24), .HEIGHT(24), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_pu_resistor_sprite (.clk(p_clk), .enable(in_pu_disp && (active_pu_sel == 3'd0)), .pixel_x(pu_px_eff), .pixel_y(pu_py_eff), .origin_x(pu_x), .origin_y(pu_y), .frame_idx(1'b0), .rgb(pu_resistor_rgb), .pixel_on(pu_resistor_on));

    // TA face sprites (ROM 32x32, scaled to 48x48)
    wire        ta_f_awkward_on;
    wire [11:0] ta_f_awkward_rgb;
    sprite_renderer #(.MEM_FILE("TA_F_Awkward_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_f_awkward_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd0)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_f_awkward_rgb), .pixel_on(ta_f_awkward_on));

    wire        ta_f_default_on;
    wire [11:0] ta_f_default_rgb;
    sprite_renderer #(.MEM_FILE("TA_F_Default_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_f_default_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd1)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_f_default_rgb), .pixel_on(ta_f_default_on));

    wire        ta_f_good_on;
    wire [11:0] ta_f_good_rgb;
    sprite_renderer #(.MEM_FILE("TA_F_Good_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_f_good_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd2)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_f_good_rgb), .pixel_on(ta_f_good_on));

    wire        ta_peem_confused_on;
    wire [11:0] ta_peem_confused_rgb;
    sprite_renderer #(.MEM_FILE("TA_Peem_Confused_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_peem_confused_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd3)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_peem_confused_rgb), .pixel_on(ta_peem_confused_on));

    wire        ta_peem_default_on;
    wire [11:0] ta_peem_default_rgb;
    sprite_renderer #(.MEM_FILE("TA_Peem_Default_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_peem_default_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd4)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_peem_default_rgb), .pixel_on(ta_peem_default_on));

    wire        ta_peem_smart_on;
    wire [11:0] ta_peem_smart_rgb;
    sprite_renderer #(.MEM_FILE("TA_Peem_Smart_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_peem_smart_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd5)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_peem_smart_rgb), .pixel_on(ta_peem_smart_on));

    wire        ta_ping_default_on;
    wire [11:0] ta_ping_default_rgb;
    sprite_renderer #(.MEM_FILE("TA_Ping_Default_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_ping_default_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd6)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_ping_default_rgb), .pixel_on(ta_ping_default_on));

    wire        ta_ping_sleeping_on;
    wire [11:0] ta_ping_sleeping_rgb;
    sprite_renderer #(.MEM_FILE("TA_Ping_Sleeping_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_ping_sleeping_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd7)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_ping_sleeping_rgb), .pixel_on(ta_ping_sleeping_on));

    wire        ta_ping_wellrested_on;
    wire [11:0] ta_ping_wellrested_rgb;
    sprite_renderer #(.MEM_FILE("TA_Ping_WellRested_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_ping_wellrested_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd8)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_ping_wellrested_rgb), .pixel_on(ta_ping_wellrested_on));

    wire        ta_prince_default_on;
    wire [11:0] ta_prince_default_rgb;
    sprite_renderer #(.MEM_FILE("TA_Prince_Default_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_prince_default_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd9)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_prince_default_rgb), .pixel_on(ta_prince_default_on));

    wire        ta_prince_kissfilter_on;
    wire [11:0] ta_prince_kissfilter_rgb;
    sprite_renderer #(.MEM_FILE("TA_Prince_KissFilter_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_prince_kissfilter_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd10)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_prince_kissfilter_rgb), .pixel_on(ta_prince_kissfilter_on));

    wire        ta_prince_laughing_on;
    wire [11:0] ta_prince_laughing_rgb;
    sprite_renderer #(.MEM_FILE("TA_Prince_Laughing_32x32.mem"), .WIDTH(32), .HEIGHT(32), .FRAMES(1), .USE_TRANSPARENCY(1'b1))
    u_ta_prince_laughing_sprite (.clk(p_clk), .enable(in_ta_disp && (active_ta_sel == 4'd11)), .pixel_x(ta_px_eff), .pixel_y(ta_py_eff), .origin_x(ta_x), .origin_y(ta_y), .frame_idx(1'b0), .rgb(ta_prince_laughing_rgb), .pixel_on(ta_prince_laughing_on));

    // Background (640x480)
    wire        bg_on;
    wire [11:0] bg_rgb;
    sprite_renderer #(
        .MEM_FILE         ("Background Updated_640x480.mem"),
        .WIDTH            (640),
        .HEIGHT           (480),
        .FRAMES           (1),
        .USE_TRANSPARENCY (1'b0)
    ) u_bg_single (
        .clk       (p_clk),
        .enable    (1'b1),
        .pixel_x   (x),
        .pixel_y   (y),
        .origin_x  (10'd0),
        .origin_y  (10'd0),
        .frame_idx (1'b0),
        .rgb       (bg_rgb),
        .pixel_on  (bg_on)
    );

    // 7. Layer Multiplexing & 1-Cycle Pipeline Alignment
    wire p1_shield_vis = shield_p1_active && (x >= (P1_X + PADDLE_W + 4)) && (x < (P1_X + PADDLE_W + 8)) &&
                         (y >= p1_y) && (y < (p1_y + p1_h_cur));
    wire p2_shield_vis = shield_p2_active && (x >= (P2_X - 8)) && (x < (P2_X - 4)) &&
                         (y >= p2_y) && (y < (p2_y + p2_h_cur));

    wire        paddle_on  = as_paddle_p1_on || as_paddle_p2_on || long_p1_on || long_p2_on || p1_shield_vis || p2_shield_vis;
    wire [11:0] paddle_rgb = as_paddle_p1_on ? as_paddle_p1_rgb :
                             as_paddle_p2_on ? as_paddle_p2_rgb :
                             long_p1_on      ? long_p1_rgb :
                             long_p2_on      ? long_p2_rgb :
                             (p1_shield_vis || p2_shield_vis) ? 12'h0FF : 12'hFF0;

    reg         powerup_on;
    reg  [11:0] powerup_rgb;
    always @(*) begin
        if (pu_burned_ic_on)      begin powerup_on = 1'b1; powerup_rgb = pu_burned_ic_rgb; end
        else if (pu_coffee_on)    begin powerup_on = 1'b1; powerup_rgb = pu_coffee_rgb;    end
        else if (pu_led_on)       begin powerup_on = 1'b1; powerup_rgb = pu_led_rgb;       end
        else if (pu_opamp_on)     begin powerup_on = 1'b1; powerup_rgb = pu_opamp_rgb;     end
        else if (pu_resistor_on)  begin powerup_on = 1'b1; powerup_rgb = pu_resistor_rgb;  end
        else                      begin powerup_on = 1'b0; powerup_rgb = 12'h000;          end
    end

    wire ta_touches_p1 = (ball_x < (P1_X + PADDLE_W)) && ((ball_x + BALL_S) > P1_X) &&
                         (ball_y < (p1_y + p1_h_cur)) && ((ball_y + BALL_S) > p1_y);
    wire ta_touches_p2 = (ball_x < (P2_X + PADDLE_W)) && ((ball_x + BALL_S) > P2_X) &&
                         (ball_y < (p2_y + p2_h_cur)) && ((ball_y + BALL_S) > p2_y);
    wire shield_blocks_ta = (shield_p1_active && ta_touches_p1) || (shield_p2_active && ta_touches_p2);

    reg         user_on;
    reg  [11:0] user_rgb;
    always @(*) begin
        if (shield_blocks_ta)             begin user_on = 1'b0; user_rgb = 12'h000;                   end
        else if (ta_f_awkward_on)         begin user_on = 1'b1; user_rgb = ta_f_awkward_rgb;          end
        else if (ta_f_default_on)         begin user_on = 1'b1; user_rgb = ta_f_default_rgb;          end
        else if (ta_f_good_on)            begin user_on = 1'b1; user_rgb = ta_f_good_rgb;             end
        else if (ta_peem_confused_on)     begin user_on = 1'b1; user_rgb = ta_peem_confused_rgb;      end
        else if (ta_peem_default_on)      begin user_on = 1'b1; user_rgb = ta_peem_default_rgb;       end
        else if (ta_peem_smart_on)        begin user_on = 1'b1; user_rgb = ta_peem_smart_rgb;         end
        else if (ta_ping_default_on)      begin user_on = 1'b1; user_rgb = ta_ping_default_rgb;       end
        else if (ta_ping_sleeping_on)     begin user_on = 1'b1; user_rgb = ta_ping_sleeping_rgb;      end
        else if (ta_ping_wellrested_on)   begin user_on = 1'b1; user_rgb = ta_ping_wellrested_rgb;    end
        else if (ta_prince_default_on)    begin user_on = 1'b1; user_rgb = ta_prince_default_rgb;     end
        else if (ta_prince_kissfilter_on) begin user_on = 1'b1; user_rgb = ta_prince_kissfilter_rgb;  end
        else if (ta_prince_laughing_on)   begin user_on = 1'b1; user_rgb = ta_prince_laughing_rgb;    end
        else                              begin user_on = 1'b0; user_rgb = 12'h000;                   end
    end

    reg        video_on_q;
    reg [9:0]  x_q, y_q;
    reg [1:0]  game_state_q;
    reg [6:0]  score_p1_q, score_p2_q;
    reg [9:0]  ball_x_q, ball_y_q;

    always @(posedge p_clk) begin
        video_on_q   <= video_on;
        x_q          <= x;
        y_q          <= y;
        game_state_q <= game_state;
        score_p1_q   <= score_p1_adj;
        score_p2_q   <= score_p2_adj;
        ball_x_q     <= ball_x;
        ball_y_q     <= ball_y;
    end

    wire led_flash_vis = (flash_timer != 7'd0) && (flash_timer[2:0] < 3'd4);

    wire [11:0] rgb_out;
    vga_render_mux #(
        .OBS_COLOR (12'hFFF)
    ) u_render_mux (
        .video_on        (video_on_q),
        .pixel_x         (x_q),
        .pixel_y         (y_q),
        .game_state      (game_state_q),
        .score_p1        (score_p1_q),
        .score_p2        (score_p2_q),
        .obs_active      (led_flash_vis),
        .obs_x           (10'd0),
        .obs_y           (10'd0),
        .obs_w           (10'd640),
        .obs_h           (10'd480),
        .ui_overlay_on   (as_logo_on),
        .ui_overlay_rgb  (as_logo_rgb),
        .score_digit_on  (1'b0),
        .score_digit_rgb (12'h000),
        .user_on         (user_on),
        .user_rgb        (user_rgb),
        .powerup_on      (powerup_on),
        .powerup_rgb     (powerup_rgb),
        .paddle_on       (paddle_on),
        .paddle_rgb      (paddle_rgb),
        .bg_on           (bg_on),
        .bg_rgb          (bg_rgb),
        .rgb_out         (rgb_out)
    );

    assign VGA_R = rgb_out[11:8];
    assign VGA_G = rgb_out[7:4];
    assign VGA_B = rgb_out[3:0];

endmodule