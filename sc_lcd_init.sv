// =============================================================================
// sc_lcd_init.sv
// HD44780 initialization FSM - single-cycle RISC-V LCD controller
//
// Executes the mandatory HD44780 initialization sequence after power-on:
//   0) Power-on wait (~15 ms)
//   1) 0x38 - Function Set  (8-bit bus, 2 lines, 5x8 font)
//   2) 0x0C - Display ON    (display on, cursor off, blink off)
//   3) 0x01 - Clear Display (clears all DDRAM, cursor to home)
//   4) 0x06 - Entry Mode    (auto-increment cursor, no display shift)
//
// -- FSM style ----------------------------------------------------------------
//   3-block Moore FSM:
//     Block 1 (sequential)  : state, delay_cnt, cmd_idx
//     Block 2 (combinational): next_state, next_delay_cnt, next_cmd_idx
//     Block 3 (combinational): lcd_data, lcd_rs, lcd_rw, lcd_e, done
//
// -- Timing -------------------------------------------------------------------
//   All delays assume a 50 MHz clock (20 ns period).
// =============================================================================

`timescale 1ns / 1ps

module sc_lcd_init (
    input  logic       clk,
    input  logic       rst,    // synchronous active-high reset
    input  logic       start,  // assert to begin initialization
    output logic       done,   // high once all init commands are sent

    // Physical LCD bus (HD44780)
    output logic [7:0] lcd_data,
    output logic       lcd_rs,
    output logic       lcd_rw,
    output logic       lcd_e
);

    // =========================================================================
    // Timing parameters (50 MHz clock)
    // =========================================================================
    localparam logic [31:0] DELAY_POWER_ON = 32'd750_000; // ~15 ms
    localparam logic [31:0] DELAY_STD_CMD  = 32'd2_000;   // ~40 us
    localparam logic [31:0] DELAY_CLR_CMD  = 32'd90_000;  // ~1.8 ms (Clear/Home)
    localparam logic [31:0] DELAY_PULSE_E  = 32'd50;      // ~1 us

    // =========================================================================
    // Init command ROM and delay ROM
    // =========================================================================
    localparam int NUM_CMDS = 4;

    logic [7:0]  cmd_rom [0:NUM_CMDS-1];
    logic [31:0] dly_rom [0:NUM_CMDS-1];

    initial begin
        cmd_rom[0] = 8'h38; dly_rom[0] = DELAY_STD_CMD; // Function Set
        cmd_rom[1] = 8'h0C; dly_rom[1] = DELAY_STD_CMD; // Display ON
        cmd_rom[2] = 8'h01; dly_rom[2] = DELAY_CLR_CMD; // Clear Display
        cmd_rom[3] = 8'h06; dly_rom[3] = DELAY_STD_CMD; // Entry Mode Set
    end

    // =========================================================================
    // FSM state encoding
    // =========================================================================
    typedef enum logic [2:0] {
        S_IDLE       = 3'd0,
        S_POWER_WAIT = 3'd1,
        S_SETUP      = 3'd2,
        S_PULSE      = 3'd3,
        S_WAIT       = 3'd4,
        S_DONE       = 3'd5
    } state_t;

    state_t      state, next_state;
    logic [31:0] delay_cnt, next_delay_cnt;
    logic [2:0]  cmd_idx,   next_cmd_idx;

    // =========================================================================
    // Block 1: Sequential — register state, counter, command index
    // =========================================================================
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            state     <= S_IDLE;
            delay_cnt <= '0;
            cmd_idx   <= '0;
        end else begin
            state     <= next_state;
            delay_cnt <= next_delay_cnt;
            cmd_idx   <= next_cmd_idx;
        end
    end

    // =========================================================================
    // Block 2: Combinational — next state, counter, and command index
    // =========================================================================
    always_comb begin
        next_state     = state;
        next_delay_cnt = delay_cnt;
        next_cmd_idx   = cmd_idx;

        unique case (state)
            // -----------------------------------------------------------------
            S_IDLE: begin
                if (start) begin
                    next_state     = S_POWER_WAIT;
                    next_delay_cnt = DELAY_POWER_ON;
                    next_cmd_idx   = '0;
                end
            end

            // -----------------------------------------------------------------
            S_POWER_WAIT: begin
                if (delay_cnt > 0)
                    next_delay_cnt = delay_cnt - 1;
                else
                    next_state = S_SETUP;
            end

            // -----------------------------------------------------------------
            // S_SETUP: one idle cycle to present command on the bus before E
            // -----------------------------------------------------------------
            S_SETUP: begin
                if (cmd_idx < NUM_CMDS) begin
                    next_state     = S_PULSE;
                    next_delay_cnt = DELAY_PULSE_E;
                end else
                    next_state = S_DONE;
            end

            // -----------------------------------------------------------------
            S_PULSE: begin
                if (delay_cnt > 0)
                    next_delay_cnt = delay_cnt - 1;
                else begin
                    next_state     = S_WAIT;
                    next_delay_cnt = dly_rom[cmd_idx];
                end
            end

            // -----------------------------------------------------------------
            S_WAIT: begin
                if (delay_cnt > 0)
                    next_delay_cnt = delay_cnt - 3'd1;
                else begin
                    next_cmd_idx = cmd_idx + 3'd1;
                    next_state   = S_SETUP;
                end
            end

            // -----------------------------------------------------------------
            S_DONE: next_state = S_DONE;

            default: begin
                next_state     = S_IDLE;
                next_delay_cnt = '0;
                next_cmd_idx   = '0;
            end
        endcase
    end

    // =========================================================================
    // Block 3: Output logic (Moore)
    // =========================================================================
    logic [7:0] cur_cmd;

    always_comb begin
        cur_cmd  = (cmd_idx < NUM_CMDS) ? cmd_rom[cmd_idx] : 8'h00;
        lcd_data = 8'h00;
        lcd_rs   = 1'b0;
        lcd_rw   = 1'b0;
        lcd_e    = 1'b0;
        done     = 1'b0;

        unique case (state)
            S_IDLE, S_POWER_WAIT: ; // bus idle

            S_SETUP: begin
                lcd_data = cur_cmd;
                lcd_rs   = 1'b0;
                lcd_rw   = 1'b0;
                lcd_e    = 1'b0;
            end

            S_PULSE: begin
                lcd_data = cur_cmd;
                lcd_rs   = 1'b0;
                lcd_rw   = 1'b0;
                lcd_e    = 1'b1;
            end

            S_WAIT: begin
                lcd_data = cur_cmd;
                lcd_rs   = 1'b0;
                lcd_rw   = 1'b0;
                lcd_e    = 1'b0;
            end

            S_DONE: done = 1'b1;

            default: ;
        endcase
    end

endmodule
