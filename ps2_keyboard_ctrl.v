`timescale 1ns / 1ps

module ps2_keyboard_ctrl (
    input  wire clk,             // 100MHz
    input  wire rst,             // Active-high reset
    input  wire ps2_clk,
    input  wire ps2_data,
    output reg  key_p1_up,       // Reserved / optional
    output reg  key_p1_down,     // Reserved / optional
    output reg  key_p2_up,       // W (0x1D)
    output reg  key_p2_down,     // S (0x1B)
    output reg  key_a_pulse,     // 1-cycle pulse when A is pressed (0x1C)
    output reg  key_d_pulse,     // 1-cycle pulse when D is pressed (0x23)
    output reg  key_space_pulse  // 1-cycle pulse when Space is pressed (0x29)
);
    // Timeout: if no falling edge arrives for too long, drop the partial frame
    localparam TIMEOUT = 16'd20000;  // 200us @ 100MHz

    // 1. Synchronize (2-stage FF) + glitch-filter PS2_CLK and PS2_DATA
    reg [1:0] clk_sync, data_sync;
    reg [7:0] clk_filter, data_filter;
    reg       ps2_clk_clean, ps2_clk_prev;
    reg       ps2_data_clean;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            clk_sync       <= 2'b11;
            data_sync      <= 2'b11;
            clk_filter     <= 8'hFF;
            data_filter    <= 8'hFF;
            ps2_clk_clean  <= 1'b1;
            ps2_clk_prev   <= 1'b1;
            ps2_data_clean <= 1'b1;
        end else begin
            clk_sync    <= {clk_sync[0],  ps2_clk};
            data_sync   <= {data_sync[0], ps2_data};

            clk_filter  <= {clk_filter[6:0],  clk_sync[1]};
            data_filter <= {data_filter[6:0], data_sync[1]};

            if (clk_filter == 8'hFF)       ps2_clk_clean <= 1'b1;
            else if (clk_filter == 8'h00)  ps2_clk_clean <= 1'b0;

            if (data_filter == 8'hFF)      ps2_data_clean <= 1'b1;
            else if (data_filter == 8'h00) ps2_data_clean <= 1'b0;

            ps2_clk_prev <= ps2_clk_clean;
        end
    end

    wire ps2_negedge = ps2_clk_prev & ~ps2_clk_clean;

    // 2. Receive 11-bit frame: start, d0..d7, parity, stop
    reg [3:0]  bit_cnt;
    reg [10:0] shift_reg;
    reg [7:0]  scan_code;
    reg        scan_ready;
    reg [15:0] timeout_cnt;

    wire start_ok  = ~shift_reg[1];
    wire stop_ok   = ps2_data_clean;
    wire parity_ok = ^{shift_reg[9:2], shift_reg[10]};  // odd parity: XOR = 1
    wire frame_ok  = start_ok & stop_ok & parity_ok;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            bit_cnt     <= 4'd0;
            shift_reg   <= 11'd0;
            scan_code   <= 8'd0;
            scan_ready  <= 1'b0;
            timeout_cnt <= 16'd0;
        end else begin
            scan_ready <= 1'b0;

            if (ps2_negedge) begin
                timeout_cnt <= 16'd0;
                shift_reg   <= {ps2_data_clean, shift_reg[10:1]};

                if (bit_cnt == 4'd10) begin
                    bit_cnt <= 4'd0;
                    if (frame_ok) begin
                        scan_code  <= shift_reg[9:2];
                        scan_ready <= 1'b1;
                    end
                end else begin
                    bit_cnt <= bit_cnt + 4'd1;
                end
            end else if (bit_cnt != 4'd0) begin
                if (timeout_cnt >= TIMEOUT) begin
                    bit_cnt     <= 4'd0;
                    timeout_cnt <= 16'd0;
                end else begin
                    timeout_cnt <= timeout_cnt + 16'd1;
                end
            end
        end
    end

    // 3. Decode Make / Break (F0) & Extended prefix (E0)
    reg break_flag;
    reg ext_flag;
    reg key_a_held;
    reg key_d_held;
    reg key_space_held;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            break_flag      <= 1'b0;
            ext_flag        <= 1'b0;
            key_p1_up       <= 1'b0;
            key_p1_down     <= 1'b0;
            key_p2_up       <= 1'b0;
            key_p2_down     <= 1'b0;
            key_a_held      <= 1'b0;
            key_d_held      <= 1'b0;
            key_space_held  <= 1'b0;
            key_a_pulse     <= 1'b0;
            key_d_pulse     <= 1'b0;
            key_space_pulse <= 1'b0;
        end else begin
            key_a_pulse     <= 1'b0;
            key_d_pulse     <= 1'b0;
            key_space_pulse <= 1'b0;

            if (scan_ready) begin
                if (scan_code == 8'hF0) begin
                    break_flag <= 1'b1;
                end else if (scan_code == 8'hE0) begin
                    ext_flag <= 1'b1;
                end else begin
                    if (!ext_flag) begin
                        case (scan_code)
                            8'h1D: key_p2_up   <= ~break_flag; // W -> P2 Up
                            8'h1B: key_p2_down <= ~break_flag; // S -> P2 Down
                            8'h1C: begin                        // A -> Select Prev TA
                                if (break_flag) begin
                                    key_a_held <= 1'b0;
                                end else if (!key_a_held) begin
                                    key_a_held  <= 1'b1;
                                    key_a_pulse <= 1'b1;
                                end
                            end
                            8'h23: begin                        // D -> Select Next TA
                                if (break_flag) begin
                                    key_d_held <= 1'b0;
                                end else if (!key_d_held) begin
                                    key_d_held  <= 1'b1;
                                    key_d_pulse <= 1'b1;
                                end
                            end
                            8'h29: begin                        // Space -> Play/Pause
                                if (break_flag) begin
                                    key_space_held <= 1'b0;
                                end else if (!key_space_held) begin
                                    key_space_held  <= 1'b1;
                                    key_space_pulse <= 1'b1;
                                end
                            end
                            default: ;
                        endcase
                    end
                    break_flag <= 1'b0;
                    ext_flag   <= 1'b0;
                end
            end
        end
    end
endmodule