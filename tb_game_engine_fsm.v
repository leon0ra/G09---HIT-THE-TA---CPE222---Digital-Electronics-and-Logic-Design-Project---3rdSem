`timescale 1ns / 1ps

// Self-checking testbench for game_engine_fsm (corrected version).
// Every check prints [PASS] / [FAIL]; the summary is printed at the end.
//
// Expected values are derived from the default parameters:
//   screen 640x480, paddle 16x80, ball 16x16, P_SPEED = 5
//   start: ball (312,232), vx = +4, vy = +2, both paddles at y = 200
//   each paddle hit: speed +1 (max 9), vy chosen by hit zone
module tb_game_engine_fsm;

    // Clock and DUT signals
    reg clk = 1'b0;
    always #5 clk = ~clk;                       // 100MHz

    reg        rst        = 1'b0;
    reg        tick_60hz  = 1'b0;
    reg        run_enable = 1'b0;
    reg        p1_up      = 1'b0;
    reg        p1_down    = 1'b0;
    reg        p2_up      = 1'b0;
    reg        p2_down    = 1'b0;

    wire [1:0] game_state;
    wire [9:0] ball_x, ball_y, p1_y, p2_y;
    wire [6:0] score_p1, score_p2, time_sec;
    wire       hit_event, goal_event;

    game_engine_fsm dut (
        .clk        (clk),
        .rst        (rst),
        .tick_60hz  (tick_60hz),
        .run_enable (run_enable),
        .p1_up      (p1_up),
        .p1_down    (p1_down),
        .p2_up      (p2_up),
        .p2_down    (p2_down),
        .game_state (game_state),
        .ball_x     (ball_x),
        .ball_y     (ball_y),
        .p1_y       (p1_y),
        .p2_y       (p2_y),
        .score_p1   (score_p1),
        .score_p2   (score_p2),
        .time_sec   (time_sec),
        .hit_event  (hit_event),
        .goal_event (goal_event)
    );

    localparam S_START     = 2'd0;
    localparam S_PLAYING   = 2'd1;
    localparam S_PAUSED    = 2'd2;
    localparam S_GAME_OVER = 2'd3;

    // Event monitors: count pulses and make sure each lasts 1 cycle
    integer hit_count    = 0;
    integer goal_count   = 0;
    integer pulse_errors = 0;
    reg     hit_prev     = 1'b0;
    reg     goal_prev    = 1'b0;
    reg     clear_cnt    = 1'b0;

    always @(posedge clk) begin
        hit_prev  <= hit_event;
        goal_prev <= goal_event;

        if (clear_cnt) begin
            hit_count  <= 0;
            goal_count <= 0;
        end else begin
            if (hit_event)  hit_count  <= hit_count  + 1;
            if (goal_event) goal_count <= goal_count + 1;
        end

        if ((hit_event && hit_prev) || (goal_event && goal_prev))
            pulse_errors <= pulse_errors + 1;
    end

    // Helper tasks
    integer errors = 0;
    integer checks = 0;

    task check_eq;
        input integer actual;
        input integer expected;
        input [8*40-1:0] name;
        begin
            checks = checks + 1;
            if (actual === expected)
                $display("[PASS] %0s = %0d", name, actual);
            else begin
                errors = errors + 1;
                $display("[FAIL] %0s: got %0d, expected %0d", name, actual, expected);
            end
        end
    endtask

    // One game frame: a 1-cycle tick, then a few idle cycles so every
    // output has settled before the next check.
    task frame;
        begin
            @(negedge clk); tick_60hz = 1'b1;
            @(negedge clk); tick_60hz = 1'b0;
            @(negedge clk);
            @(negedge clk);
        end
    endtask

    task frames;
        input integer n;
        integer i;
        begin
            for (i = 0; i < n; i = i + 1) frame;
        end
    endtask

    task reset_dut;
        begin
            @(negedge clk);
            rst        = 1'b1;
            clear_cnt  = 1'b1;
            run_enable = 1'b0;
            p1_up = 1'b0; p1_down = 1'b0;
            p2_up = 1'b0; p2_down = 1'b0;
            repeat (3) @(negedge clk);
            rst        = 1'b0;
            clear_cnt  = 1'b0;
            @(negedge clk);
        end
    endtask

    // Reset, enable play and run the START -> PLAYING transition frame
    task start_game;
        begin
            reset_dut;
            run_enable = 1'b1;
            frame;
        end
    endtask

    // Watchdog
    initial begin
        #20_000_000;
        $display("[FAIL] watchdog timeout");
        $finish;
    end

    // Test sequence
    integer snap_x, snap_y, snap_s1, snap_s2;

    initial begin
        // Test 1: reset values 
        $display("--- Test 1: reset values ---");
        reset_dut;
        check_eq(game_state, S_START, "state after reset");
        check_eq(p1_y,       200,     "p1_y after reset");
        check_eq(p2_y,       200,     "p2_y after reset");
        check_eq(ball_x,     312,     "ball_x after reset");
        check_eq(ball_y,     232,     "ball_y after reset");
        check_eq(score_p1,   0,       "score_p1 after reset");
        check_eq(score_p2,   0,       "score_p2 after reset");
        check_eq(time_sec,   90,      "time_sec after reset");

        // Test 2: START -> PLAYING 
        $display("--- Test 2: START state ---");
        frame;                                   // run_enable = 0
        check_eq(game_state, S_START,   "stays in START when disabled");
        run_enable = 1'b1;
        frame;
        check_eq(game_state, S_PLAYING, "START -> PLAYING");
        check_eq(ball_x,     312,       "ball idle in transition frame");

        // Test 3: ball movement (vx = 4, vy = 2)
        $display("--- Test 3: ball movement ---");
        frame;
        check_eq(ball_x, 316, "ball_x after 1 frame");
        check_eq(ball_y, 234, "ball_y after 1 frame");
        frames(2);
        check_eq(ball_x, 324, "ball_x after 3 frames");
        check_eq(ball_y, 238, "ball_y after 3 frames");

        // Test 4: paddle movement
        $display("--- Test 4: paddle movement ---");
        start_game;
        p1_up = 1'b1;
        p2_down = 1'b1;
        frames(3);
        check_eq(p1_y, 185, "p1_y after 3 frames up");
        check_eq(p2_y, 215, "p2_y after 3 frames down");
        p1_down = 1'b1;                          // both pressed: no movement
        frame;
        check_eq(p1_y, 185, "up+down together = no movement");

        // Test 5: paddle clamping
        $display("--- Test 5: paddle clamping ---");
        start_game;
        p1_up = 1'b1;
        frames(45);
        check_eq(p1_y, 0,   "p1_y clamped at top");
        p1_up   = 1'b0;
        p1_down = 1'b1;
        frames(100);
        check_eq(p1_y, 400, "p1_y clamped at bottom");

        // Test 6: bottom wall bounce
        // The ball would score long before reaching the wall on its own,
        // so we place it near the bottom with a hierarchical write.
        $display("--- Test 6: wall bounce gives exactly 1 hit ---");
        start_game;
        @(negedge clk);
        dut.ball_y = 10'd460;                    // vy is +2 after reset
        frame;
        check_eq(hit_count, 0,   "no hit before wall");
        check_eq(ball_y,    462, "ball_y just before wall");
        frame;
        check_eq(hit_count, 1,   "exactly one hit on wall bounce");
        check_eq(ball_y,    464, "ball_y clamped to wall");
        check_eq(dut.vy,    -2,  "vy flipped after wall");
        frame;
        check_eq(hit_count, 1,   "no extra hit after bounce");
        check_eq(ball_y,    462, "ball moving up after bounce");

        // Test 7: right paddle hit
        // Ball reaches the P2 face on frame 66 at y = 364.
        // P2 is moved down 20 frames (y = 300), so the hit offset is
        // +32 -> steepest zone -> vy = +6; speed becomes 5.
        $display("--- Test 7: right paddle hit ---");
        start_game;
        p2_down = 1'b1;
        frames(20);
        p2_down = 1'b0;
        frames(46);                              // 66 frames in total
        check_eq(p2_y,       300, "p2_y moved down");
        check_eq(hit_count,  1,   "one paddle hit");
        check_eq(goal_count, 0,   "no goal when paddle saves");
        check_eq(ball_x,     576, "ball_x snapped to paddle face");
        check_eq(dut.vx,    -5,   "vx flipped left and sped up");
        check_eq(dut.vy,     6,   "vy steep after edge hit");
        frame;
        check_eq(ball_x,     571, "ball moves left after hit");
        check_eq(ball_y,     370, "ball moves down after hit");

        // Test 8: scoring
        $display("--- Test 8: scoring on the right edge ---");
        start_game;
        frames(77);
        check_eq(goal_count, 0,   "no goal before the edge");
        check_eq(score_p1,   0,   "score_p1 before goal");
        frame;
        check_eq(goal_count, 1,   "one goal_event");
        check_eq(score_p1,   1,   "P1 scores on right edge");
        check_eq(score_p2,   0,   "score_p2 unchanged");
        check_eq(ball_x,     312, "ball reset x");
        check_eq(ball_y,     232, "ball reset y");
        check_eq(dut.vx,    -4,   "serve to the left after P1 goal");

        // Test 9: pause / resume
        $display("--- Test 9: pause and resume ---");
        start_game;
        frames(5);
        frame;                                   // still enabled
        run_enable = 1'b0;
        frame;                                   // PLAYING -> PAUSED
        check_eq(game_state, S_PAUSED, "PLAYING -> PAUSED");
        snap_x = ball_x;
        snap_y = ball_y;
        frames(5);
        check_eq(ball_x, snap_x, "ball_x frozen in PAUSED");
        check_eq(ball_y, snap_y, "ball_y frozen in PAUSED");
        run_enable = 1'b1;
        frame;                                   // PAUSED -> PLAYING
        check_eq(game_state, S_PLAYING, "PAUSED -> PLAYING");
        frame;
        check_eq(ball_x, snap_x + 4, "ball moves again after resume");

        // Test 10: clock and game over
        $display("--- Test 10: countdown and game over ---");
        start_game;
        frames(59);
        check_eq(time_sec, 90, "time_sec after 59 frames");
        frame;
        check_eq(time_sec, 89, "time_sec after 60 frames");
        frames(5339);                            // 5399 playing frames
        check_eq(game_state, S_PLAYING, "still PLAYING at 00:01");
        check_eq(time_sec,   1,         "time_sec = 1");
        frame;                                   // 5400th playing frame
        check_eq(game_state, S_GAME_OVER, "GAME_OVER exactly at 00:00");
        check_eq(time_sec,   0,           "time_sec = 0");

        // Frozen in GAME_OVER
        snap_x  = ball_x;
        snap_y  = ball_y;
        snap_s1 = score_p1;
        snap_s2 = score_p2;
        p1_up = 1'b1;
        frames(10);
        check_eq(ball_x,     snap_x,      "ball_x frozen in GAME_OVER");
        check_eq(ball_y,     snap_y,      "ball_y frozen in GAME_OVER");
        check_eq(score_p1,   snap_s1,     "score_p1 frozen in GAME_OVER");
        check_eq(score_p2,   snap_s2,     "score_p2 frozen in GAME_OVER");
        check_eq(game_state, S_GAME_OVER, "GAME_OVER only exits via rst");

        // Test 11: reset from GAME_OVER 
        $display("--- Test 11: reset from GAME_OVER ---");
        reset_dut;
        check_eq(game_state, S_START, "state after reset");
        check_eq(time_sec,   90,      "time_sec after reset");
        check_eq(score_p1,   0,       "score_p1 after reset");
        check_eq(score_p2,   0,       "score_p2 after reset");

        // Test 12: no bounce from behind a paddle
        // Ball is placed behind P1's front face (x = 48) while overlapping
        // it vertically. It must keep flying, not teleport back.
        $display("--- Test 12: no bounce from behind paddle ---");
        start_game;
        @(negedge clk);
        dut.ball_x = 10'd40;
        dut.vx     = -10'sd4;
        frame;
        check_eq(hit_count, 0,  "no hit from behind paddle");
        check_eq(ball_x,    36, "ball keeps flying left");
        check_eq(dut.vx,   -4,  "vx unchanged");

        // ---------- Pulse width check ----------
        check_eq(pulse_errors, 0, "event pulses all 1 cycle wide");

        // ---------- Summary ----------
        $display("==================================================");
        if (errors == 0)
            $display("ALL %0d CHECKS PASSED", checks);
        else
            $display("%0d of %0d CHECKS FAILED", errors, checks);
        $display("==================================================");
        $finish;
    end

endmodule