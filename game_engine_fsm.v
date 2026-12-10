`timescale 1ns / 1ps

module game_engine_fsm #(
    parameter        SCREEN_W      = 640,
    parameter        SCREEN_H      = 480,
    parameter        PADDLE_W      = 16,
    parameter        PADDLE_H      = 80,
    parameter        P1_X          = 32,
    parameter        P2_X          = SCREEN_W - 32 - PADDLE_W,
    parameter        BALL_S        = 16,
    parameter        P_SPEED       = 5,
    parameter signed INIT_VX_MAG   = 10'sd4,  // Initial horizontal speed (px/frame)
    parameter signed MAX_VX_MAG    = 10'sd9,  // Max horizontal speed (px/frame)
    parameter signed SPEED_STEP    = 10'sd1,  // Speed increase per paddle hit
    parameter signed VY_STEP       = 10'sd2,  // Vertical angle step by hit position
    parameter signed MAX_VY_MAG    = 10'sd6   // Max vertical speed (px/frame)
)(
    input  wire       clk,               // 100MHz system clock
    input  wire       rst,               // Debounced BTNC reset
    input  wire       tick_60hz,         // 60Hz frame tick (1 clk cycle per frame)
    input  wire       run_enable,        // 1 = PLAYING, 0 = PAUSED
    input  wire       extra_time_active, // 1 while Coffee bonus frames remain
    input  wire       p1_up,
    input  wire       p1_down,
    input  wire       p2_up,
    input  wire       p2_down,

    output reg  [1:0] game_state,
    output reg  [9:0] ball_x,
    output reg  [9:0] ball_y,
    output reg  [9:0] p1_y,
    output reg  [9:0] p2_y,
    output reg  [6:0] score_p1,   // 0..99
    output reg  [6:0] score_p2,   // 0..99
    output reg  [6:0] time_sec,   // 90..0 (01:30 -> 00:00)
    output reg        hit_event,
    output reg        goal_event
);
    localparam S_START     = 2'd0;
    localparam S_PLAYING   = 2'd1;
    localparam S_PAUSED    = 2'd2;
    localparam S_GAME_OVER = 2'd3;

    localparam [9:0] INIT_BALL_X = (SCREEN_W - BALL_S) / 2;
    localparam [9:0] INIT_BALL_Y = (SCREEN_H - BALL_S) / 2;
    localparam [9:0] INIT_PAD_Y  = (SCREEN_H - PADDLE_H) / 2;

    localparam signed [11:0] S_SCREEN_W      = SCREEN_W;
    localparam signed [11:0] S_SCREEN_H      = SCREEN_H;
    localparam signed [11:0] S_PADDLE_W      = PADDLE_W;
    localparam signed [11:0] S_PADDLE_H      = PADDLE_H;
    localparam signed [11:0] S_P1_X          = P1_X;
    localparam signed [11:0] S_P2_X          = P2_X;
    localparam signed [11:0] S_BALL_S        = BALL_S;
    localparam signed [11:0] S_CENTER_OFFSET = (PADDLE_H / 2) - (BALL_S / 2);

    localparam signed [9:0] VY_MAG_Z2 = ((2 * VY_STEP) <= MAX_VY_MAG) ? (2 * VY_STEP) : MAX_VY_MAG;
    localparam signed [9:0] VY_MAG_Z3 = ((3 * VY_STEP) <= MAX_VY_MAG) ? (3 * VY_STEP) : MAX_VY_MAG;

    reg signed [9:0] vx;
    reg signed [9:0] vy;
    reg signed [9:0] speed_mag;
    reg        [5:0] frame_cnt;  // 0..59 = 1 second at 60Hz

    // Pipeline stage control
    reg stage1_valid;
    reg stage2_valid;

    // Stage 1 registered outputs (cuts critical path depth in half)
    reg signed [11:0] s1_next_bx;
    reg signed [11:0] s1_next_by;
    reg signed [9:0]  s1_next_vy;
    reg               s1_wall_hit;
    reg               s1_goal_left;
    reg               s1_goal_right;
    reg               s1_p1_hit;
    reg               s1_p2_hit;
    reg signed [11:0] s1_hit_diff;
    reg signed [9:0]  s1_spd_next;

    // Combinational scratch variables used in Stage 1
    reg signed [11:0] cur_bx;
    reg signed [11:0] next_bx_c;
    reg signed [11:0] next_by_c;
    reg signed [9:0]  next_vy_c;
    reg               wall_hit_c;
    reg signed [9:0]  spd_next_c;
    reg signed [11:0] p1_top_c, p1_bot_c, p2_top_c, p2_bot_c;

    // Choose vertical velocity from the hit offset (-PADDLE_H/2 .. +PADDLE_H/2)
    function automatic signed [9:0] calc_vy_from_hit;
        input signed [11:0] hit_diff_i;
        input signed [9:0]  cur_vy;
        reg   signed [11:0] abs_diff;
        reg   signed [9:0]  mag;
        begin
            abs_diff = (hit_diff_i < 12'sd0) ? -hit_diff_i : hit_diff_i;

            // 4 zones from paddle centre to edge (PADDLE_H = 80 -> half = 40)
            if      (abs_diff < 12'sd10) mag = VY_STEP;
            else if (abs_diff < 12'sd20) mag = VY_STEP;
            else if (abs_diff < 12'sd30) mag = VY_MAG_Z2;
            else                         mag = VY_MAG_Z3;

            if (hit_diff_i < -12'sd4)
                calc_vy_from_hit = -mag;                          // upper half -> up
            else if (hit_diff_i > 12'sd4)
                calc_vy_from_hit =  mag;                          // lower half -> down
            else
                calc_vy_from_hit = (cur_vy < 10'sd0) ? -10'sd1 : 10'sd1; // centre -> shallow
        end
    endfunction

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            game_state    <= S_START;
            p1_y          <= INIT_PAD_Y;
            p2_y          <= INIT_PAD_Y;
            ball_x        <= INIT_BALL_X;
            ball_y        <= INIT_BALL_Y;
            speed_mag     <= INIT_VX_MAG;
            vx            <= INIT_VX_MAG;
            vy            <= VY_STEP;
            score_p1      <= 7'd0;
            score_p2      <= 7'd0;
            time_sec      <= 7'd90;
            frame_cnt     <= 6'd0;
            hit_event     <= 1'b0;
            goal_event    <= 1'b0;

            stage1_valid  <= 1'b0;
            stage2_valid  <= 1'b0;
            s1_next_bx    <= 12'sd0;
            s1_next_by    <= 12'sd0;
            s1_next_vy    <= 10'sd0;
            s1_wall_hit   <= 1'b0;
            s1_goal_left  <= 1'b0;
            s1_goal_right <= 1'b0;
            s1_p1_hit     <= 1'b0;
            s1_p2_hit     <= 1'b0;
            s1_hit_diff   <= 12'sd0;
            s1_spd_next   <= INIT_VX_MAG;
        end else begin
            // Default 1-cycle event pulses
            hit_event    <= 1'b0;
            goal_event   <= 1'b0;

            // Advance pipeline valid flags each clock
            stage2_valid <= stage1_valid;
            stage1_valid <= 1'b0;

            // STAGE 2: Compute new vy from registered hit_diff & commit state
            if (stage2_valid) begin
                if (s1_goal_left) begin
                    if (score_p2 < 7'd99) score_p2 <= score_p2 + 7'd1;
                    ball_x     <= INIT_BALL_X;
                    ball_y     <= INIT_BALL_Y;
                    speed_mag  <= INIT_VX_MAG;
                    vx         <= INIT_VX_MAG;
                    vy         <= VY_STEP;
                    goal_event <= 1'b1;
                end else if (s1_goal_right) begin
                    if (score_p1 < 7'd99) score_p1 <= score_p1 + 7'd1;
                    ball_x     <= INIT_BALL_X;
                    ball_y     <= INIT_BALL_Y;
                    speed_mag  <= INIT_VX_MAG;
                    vx         <= -INIT_VX_MAG;
                    vy         <= -VY_STEP;
                    goal_event <= 1'b1;
                end else if (s1_p1_hit) begin
                    ball_x     <= (S_P1_X + S_PADDLE_W);
                    ball_y     <= s1_next_by[9:0];
                    vx         <= s1_spd_next;
                    speed_mag  <= s1_spd_next;
                    vy         <= calc_vy_from_hit(s1_hit_diff, vy);
                    hit_event  <= 1'b1;
                end else if (s1_p2_hit) begin
                    ball_x     <= (S_P2_X - S_BALL_S);
                    ball_y     <= s1_next_by[9:0];
                    vx         <= -s1_spd_next;
                    speed_mag  <= s1_spd_next;
                    vy         <= calc_vy_from_hit(s1_hit_diff, vy);
                    hit_event  <= 1'b1;
                end else begin
                    ball_x     <= s1_next_bx[9:0];
                    ball_y     <= s1_next_by[9:0];
                    vy         <= s1_next_vy;
                    hit_event  <= s1_wall_hit;
                end
            end

            // STAGE 1: State transitions, timer, paddles, collision detection
            if (tick_60hz) begin
                case (game_state)
                    S_START: begin
                        if (run_enable)
                            game_state <= S_PLAYING;
                    end

                    S_PLAYING: begin
                        if (!run_enable) begin
                            game_state <= S_PAUSED;
                        end else begin
                            stage1_valid <= 1'b1;

                            // 1. Countdown: game ends only when base clock and bonus time finish
                            if (frame_cnt == 6'd59) begin
                                frame_cnt <= 6'd0;
                                if (time_sec > 7'd1) begin
                                    time_sec <= time_sec - 7'd1;
                                end else if (time_sec == 7'd1) begin
                                    if (extra_time_active)
                                        time_sec <= 7'd1; // Hold at 1s while bonus frames run down
                                    else begin
                                        time_sec   <= 7'd0;
                                        game_state <= S_GAME_OVER;
                                    end
                                end else begin
                                    if (!extra_time_active)
                                        game_state <= S_GAME_OVER;
                                end
                            end else begin
                                frame_cnt <= frame_cnt + 6'd1;
                            end

                            // 2. Paddle movement (up+down together = no movement)
                            if (p1_up && !p1_down && (p1_y >= P_SPEED))
                                p1_y <= p1_y - P_SPEED;
                            else if (p1_down && !p1_up && (p1_y + PADDLE_H + P_SPEED <= SCREEN_H))
                                p1_y <= p1_y + P_SPEED;

                            if (p2_up && !p2_down && (p2_y >= P_SPEED))
                                p2_y <= p2_y - P_SPEED;
                            else if (p2_down && !p2_up && (p2_y + PADDLE_H + P_SPEED <= SCREEN_H))
                                p2_y <= p2_y + P_SPEED;

                            // 3. Predicted ball position
                            cur_bx     = $signed({2'b0, ball_x});
                            next_bx_c  = cur_bx + vx;
                            next_by_c  = $signed({2'b0, ball_y}) + vy;
                            next_vy_c  = vy;
                            wall_hit_c = 1'b0;

                            // 4. Top / bottom wall clamp
                            if (next_by_c <= 12'sd0) begin
                                next_by_c  = 12'sd0;
                                next_vy_c  = -vy;
                                wall_hit_c = 1'b1;
                            end else if ((next_by_c + S_BALL_S) >= S_SCREEN_H) begin
                                next_by_c  = S_SCREEN_H - S_BALL_S;
                                next_vy_c  = -vy;
                                wall_hit_c = 1'b1;
                            end

                            // Paddle geometry (current paddle positions)
                            p1_top_c = $signed({2'b0, p1_y});
                            p1_bot_c = p1_top_c + S_PADDLE_H;
                            p2_top_c = $signed({2'b0, p2_y});
                            p2_bot_c = p2_top_c + S_PADDLE_H;

                            spd_next_c = ((speed_mag + SPEED_STEP) <= MAX_VX_MAG) ?
                                         (speed_mag + SPEED_STEP) : MAX_VX_MAG;

                            // Reset stage 1 collision flags
                            s1_next_bx    <= next_bx_c;
                            s1_next_by    <= next_by_c;
                            s1_next_vy    <= next_vy_c;
                            s1_wall_hit   <= wall_hit_c;
                            s1_spd_next   <= spd_next_c;
                            s1_goal_left  <= 1'b0;
                            s1_goal_right <= 1'b0;
                            s1_p1_hit     <= 1'b0;
                            s1_p2_hit     <= 1'b0;
                            s1_hit_diff   <= 12'sd0;

                            // 5. Goals
                            if (next_bx_c <= 12'sd0) begin
                                s1_goal_left <= 1'b1;
                            end else if ((next_bx_c + S_BALL_S) >= S_SCREEN_W) begin
                                s1_goal_right <= 1'b1;

                            // 6. Left paddle (P1)
                            end else if ((vx < 10'sd0) &&
                                         (cur_bx >= (S_P1_X + S_PADDLE_W)) &&
                                         (next_bx_c <= (S_P1_X + S_PADDLE_W)) &&
                                         ((next_by_c + S_BALL_S) >= p1_top_c) &&
                                         (next_by_c <= p1_bot_c)) begin

                                s1_p1_hit   <= 1'b1;
                                s1_hit_diff <= next_by_c - p1_top_c - S_CENTER_OFFSET;

                            // 7. Right paddle (P2)
                            end else if ((vx > 10'sd0) &&
                                         ((cur_bx + S_BALL_S) <= S_P2_X) &&
                                         ((next_bx_c + S_BALL_S) >= S_P2_X) &&
                                         ((next_by_c + S_BALL_S) >= p2_top_c) &&
                                         (next_by_c <= p2_bot_c)) begin

                                s1_p2_hit   <= 1'b1;
                                s1_hit_diff <= next_by_c - p2_top_c - S_CENTER_OFFSET;
                            end
                        end
                    end

                    S_PAUSED: begin
                        if (run_enable)
                            game_state <= S_PLAYING;
                    end

                    S_GAME_OVER: begin
                        // Hold until reset
                    end

                    default: game_state <= S_START;
                endcase
            end
        end
    end
endmodule