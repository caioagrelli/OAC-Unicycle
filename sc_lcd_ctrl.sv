// =============================================================================
// sc_lcd_ctrl.sv
// HD44780 LCD controller — MMIO-driven, single-cycle RISC-V
//
// -- Overview -----------------------------------------------------------------
//   This module bridges the MMIO interface exposed by sc_dmem to a physical
//   HD44780-compatible 16×2 LCD.  It:
//     1. Runs the mandatory HD44780 initialization sequence on reset
//        (delegated to sc_lcd_init).
//     2. Accepts character writes from the CPU via the MMIO data port and
//        displays them at the current cursor position, with automatic
//        line-wrapping (end of line 1 → line 2; end of line 2 → line 1).
//     3. Accepts control commands from the CPU via the MMIO command port:
//          CMD_CLEAR (0x01) — clear display + cursor to (0,0)
//          CMD_HOME  (0x02) — cursor to (0,0) without clearing
//
// -- MMIO interface -----------------------------------------------------------
//   lcd_valid: level-high while the CPU is performing an MMIO write.
//              Sampled on the rising edge of clk.
//   lcd_rs   : 0 = command (MMIO_LCD_CMD address), 1 = data (MMIO_LCD_DATA)
//   lcd_byte : byte value written by the CPU (WriteData[7:0])
//
//   *** Software note ***
//   The HD44780 requires ~40 µs between writes (~2 000 cycles at 50 MHz).
//   The CPU must insert sufficient NOPs or polling loops between consecutive
//   MMIO writes.  Writes arriving while the controller is busy are silently
//   ignored.
//
// -- Command encoding (lcd_rs = 0) --------------------------------------------
//   0x01  CMD_CLEAR : HD44780 "Clear Display" — erases all characters and
//                     resets the cursor to line 1, column 0.  (~1.8 ms delay)
//   0x02  CMD_HOME  : HD44780 "Return Home"   — moves cursor to line 1,
//                     column 0 without erasing.        (~1.8 ms delay)
//
// -- Cursor tracking ----------------------------------------------------------
//   col ∈ [0, 15], row ∈ {0, 1}.  Updated by this module after each write.
//   When col reaches 15, an explicit "Set DDRAM Address" command is sent to
//   the HD44780 to reposition the cursor because the two lines are not
//   contiguous in DDRAM (line 1: 0x00–0x0F, line 2: 0x40–0x4F).
//     End of line 1 → Set DDRAM 0x40 (command 0xC0)
//     End of line 2 → Set DDRAM 0x00 (command 0x80)
//
// -- FSM style ----------------------------------------------------------------
//   3-block Moore FSM (sequential / next-state / output).
//   All timing parameters assume a 50 MHz clock (20 ns period).
// =============================================================================

`timescale 1ns / 1ps

module sc_lcd_ctrl (
    input  logic       clk,
    input  logic       rst,     // active-high synchronous reset

    // -------------------------------------------------------------------------
    // MMIO interface (from sc_dmem)
    // -------------------------------------------------------------------------
    input  logic       lcd_valid,  // level: high during MMIO write cycle
    input  logic       lcd_rs,     // 0 = command, 1 = data
    input  logic [7:0] lcd_byte,   // byte written by the CPU

    // -------------------------------------------------------------------------
    // Physical LCD interface (HD44780, 8-bit mode)
    // -------------------------------------------------------------------------
    output logic [7:0] lcd_data,   // parallel data bus
    output logic       lcd_rs_pin, // register select (0=IR, 1=DR)
    output logic       lcd_rw_pin, // read/write (always 0 = write)
    output logic       lcd_e_pin,  // enable pulse

    // -------------------------------------------------------------------------
    // Status
    // -------------------------------------------------------------------------
    output logic       busy        // 1 while a write or init sequence is active
);

    // =========================================================================
    // Timing parameters (50 MHz clock)
    // =========================================================================
    localparam logic [31:0] DELAY_PULSE_E = 32'd50;      // ~1 us  — E high time
    localparam logic [31:0] DELAY_STD     = 32'd2_000;   // ~40 us — std command
    localparam logic [31:0] DELAY_CLEAR   = 32'd90_000;  // ~1.8 ms — clear/home

    // =========================================================================
    // MMIO command encoding
    // =========================================================================
    localparam logic [7:0] CMD_CLEAR = 8'h01; // clear display + cursor home
    localparam logic [7:0] CMD_HOME  = 8'h02; // cursor home, no clear
    localparam logic [7:0] CMD_LINE2 = 8'hC0; // Set DDRAM Address 0x40 → row 1, col 0

    // HD44780 Set-DDRAM-Address commands for line starts
    localparam logic [7:0] DDRAM_LINE0 = 8'h80; // 0x80 | 0x00 → row 0, col 0
    localparam logic [7:0] DDRAM_LINE1 = 8'hC0; // 0x80 | 0x40 → row 1, col 0

    // =========================================================================
    // Initialization sub-module
    // =========================================================================
    logic       init_start, init_done;
    logic [7:0] init_lcd_data;
    logic       init_lcd_rs, init_lcd_rw, init_lcd_e;

    sc_lcd_init u_init (
        .clk      (clk),
        .rst      (rst),
        .start    (init_start),
        .done     (init_done),
        .lcd_data (init_lcd_data),
        .lcd_rs   (init_lcd_rs),
        .lcd_rw   (init_lcd_rw),
        .lcd_e    (init_lcd_e)
    );

    // =========================================================================
    // FSM state encoding
    // =========================================================================
    typedef enum logic [2:0] {
        S_WAIT_INIT  = 3'd0,  // waiting for sc_lcd_init to finish
        S_IDLE       = 3'd1,  // ready — sampling lcd_valid
        S_SETUP      = 3'd2,  // bus stable, E=0 (one-cycle setup)
        S_PULSE_E    = 3'd3,  // E=1 for DELAY_PULSE_E cycles
        S_WAIT_CMD   = 3'd4,  // E=0, wait for HD44780 to execute command
        S_WRAP_SETUP = 3'd5,  // send Set-DDRAM-Address after line wrap (E=0)
        S_WRAP_PULSE = 3'd6,  // E=1
        S_WRAP_WAIT  = 3'd7   // E=0, wait
    } state_t;

    state_t state, next_state;

    // =========================================================================
    // Registered datapath signals
    // =========================================================================
    logic [31:0] delay_cnt,  next_delay_cnt;
    logic [31:0] cmd_delay,  next_cmd_delay;  // delay after the current op
    logic [7:0]  latch_byte, next_latch_byte; // captured byte from CPU
    logic        latch_rs,   next_latch_rs;   // captured RS from CPU
    logic        do_wrap,    next_do_wrap;    // pending line-wrap command
    logic [7:0]  wrap_cmd,   next_wrap_cmd;   // Set-DDRAM-Address for wrap
    logic [3:0]  col,        next_col;        // cursor column (0–15)
    logic        row,        next_row;        // cursor row    (0–1)

    // =========================================================================
    // Block 1: Sequential
    // =========================================================================
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            state      <= S_WAIT_INIT;
            delay_cnt  <= '0;
            cmd_delay  <= DELAY_STD;
            latch_byte <= '0;
            latch_rs   <= '0;
            do_wrap    <= '0;
            wrap_cmd   <= '0;
            col        <= '0;
            row        <= '0;
        end else begin
            state      <= next_state;
            delay_cnt  <= next_delay_cnt;
            cmd_delay  <= next_cmd_delay;
            latch_byte <= next_latch_byte;
            latch_rs   <= next_latch_rs;
            do_wrap    <= next_do_wrap;
            wrap_cmd   <= next_wrap_cmd;
            col        <= next_col;
            row        <= next_row;
        end
    end

    // =========================================================================
    // Block 2: Combinational — next state and registered values
    // =========================================================================
    always_comb begin
        // defaults: hold current values
        next_state      = state;
        next_delay_cnt  = delay_cnt;
        next_cmd_delay  = cmd_delay;
        next_latch_byte = latch_byte;
        next_latch_rs   = latch_rs;
        next_do_wrap    = do_wrap;
        next_wrap_cmd   = wrap_cmd;
        next_col        = col;
        next_row        = row;
        init_start      = 1'b0;

        unique case (state)

            // -----------------------------------------------------------------
            // Wait for the init FSM to finish.
            // init_start stays asserted until init_done (sc_lcd_init uses a
            // level-sensitive start — it will leave IDLE on the first cycle).
            // -----------------------------------------------------------------
            S_WAIT_INIT: begin
                init_start = 1'b1;
                if (init_done)
                    next_state = S_IDLE;
            end

            // -----------------------------------------------------------------
            // Idle: sample lcd_valid from sc_dmem.
            // All combinatorial signals (lcd_valid, lcd_rs, lcd_byte) are
            // stable at the rising edge because they reflect the instruction
            // that ran in the previous cycle.
            // -----------------------------------------------------------------
            S_IDLE: begin
                if (lcd_valid) begin
                    next_latch_byte = lcd_byte;
                    next_latch_rs   = lcd_rs;

                    // Choose execution delay
                    if (lcd_rs == 1'b0 &&
                        (lcd_byte == CMD_CLEAR || lcd_byte == CMD_HOME))
                        next_cmd_delay = DELAY_CLEAR;
                    else
                        next_cmd_delay = DELAY_STD;

                    // Line-wrap only applies to data writes at column 15
                    if (lcd_rs == 1'b1 && col == 4'd15) begin
                        next_do_wrap = 1'b1;
                        next_wrap_cmd = (row == 1'b0) ? DDRAM_LINE1 : DDRAM_LINE0;
                    end else begin
                        next_do_wrap = 1'b0;
                    end

                    next_state = S_SETUP;
                end
            end

            // -----------------------------------------------------------------
            // Setup: one cycle with the byte on the bus, E=0
            // -----------------------------------------------------------------
            S_SETUP: begin
                next_state     = S_PULSE_E;
                next_delay_cnt = DELAY_PULSE_E;
            end

            // -----------------------------------------------------------------
            // Pulse Enable
            // -----------------------------------------------------------------
            S_PULSE_E: begin
                if (delay_cnt > 0)
                    next_delay_cnt = delay_cnt - 1;
                else begin
                    next_state     = S_WAIT_CMD;
                    next_delay_cnt = cmd_delay;
                end
            end

            // -----------------------------------------------------------------
            // Wait for HD44780 to execute the command.
            // Update cursor tracking when the wait expires.
            // -----------------------------------------------------------------
            S_WAIT_CMD: begin
                if (delay_cnt > 0) begin
                    next_delay_cnt = delay_cnt - 1;
                end else begin
                    // Update cursor position
                    if (latch_rs == 1'b1) begin
                        // Data write: advance cursor
                        if (col == 4'd15) begin
                            next_col = 4'd0;
                            next_row = ~row;
                        end else begin
                            next_col = col + 4'd1;
                        end
                    end else begin
                        // Command write: update cursor tracking
                        if (latch_byte == CMD_CLEAR || latch_byte == CMD_HOME) begin
                            next_col = 4'd0;
                            next_row = 1'b0;
                        end else if (latch_byte == CMD_LINE2) begin
                            next_col = 4'd0;
                            next_row = 1'b1;
                        end
                    end

                    next_state = do_wrap ? S_WRAP_SETUP : S_IDLE;
                end
            end

            // -----------------------------------------------------------------
            // Line-wrap: send Set-DDRAM-Address command to the HD44780
            // -----------------------------------------------------------------
            S_WRAP_SETUP: begin
                next_state     = S_WRAP_PULSE;
                next_delay_cnt = DELAY_PULSE_E;
            end

            S_WRAP_PULSE: begin
                if (delay_cnt > 0)
                    next_delay_cnt = delay_cnt - 1;
                else begin
                    next_state     = S_WRAP_WAIT;
                    next_delay_cnt = DELAY_STD;
                end
            end

            S_WRAP_WAIT: begin
                if (delay_cnt > 0)
                    next_delay_cnt = delay_cnt - 1;
                else begin
                    next_do_wrap = 1'b0;
                    next_state   = S_IDLE;
                end
            end

            default: begin
                next_state = S_WAIT_INIT;
            end
        endcase
    end

    // =========================================================================
    // Block 3: Output logic (Moore)
    // =========================================================================
    logic [7:0] ctrl_data;
    logic       ctrl_rs, ctrl_rw, ctrl_e;

    always_comb begin
        ctrl_data = 8'h00;
        ctrl_rs   = 1'b0;
        ctrl_rw   = 1'b0;
        ctrl_e    = 1'b0;

        unique case (state)
            S_SETUP: begin
                ctrl_data = latch_byte;
                ctrl_rs   = latch_rs;
                ctrl_rw   = 1'b0;
                ctrl_e    = 1'b0;
            end
            S_PULSE_E: begin
                ctrl_data = latch_byte;
                ctrl_rs   = latch_rs;
                ctrl_rw   = 1'b0;
                ctrl_e    = 1'b1;
            end
            S_WAIT_CMD: begin
                ctrl_data = latch_byte;
                ctrl_rs   = latch_rs;
                ctrl_rw   = 1'b0;
                ctrl_e    = 1'b0;
            end
            S_WRAP_SETUP: begin
                ctrl_data = wrap_cmd;
                ctrl_rs   = 1'b0;
                ctrl_rw   = 1'b0;
                ctrl_e    = 1'b0;
            end
            S_WRAP_PULSE: begin
                ctrl_data = wrap_cmd;
                ctrl_rs   = 1'b0;
                ctrl_rw   = 1'b0;
                ctrl_e    = 1'b1;
            end
            S_WRAP_WAIT: begin
                ctrl_data = wrap_cmd;
                ctrl_rs   = 1'b0;
                ctrl_rw   = 1'b0;
                ctrl_e    = 1'b0;
            end
            default: ; // S_WAIT_INIT, S_IDLE: bus idle
        endcase
    end

    // =========================================================================
    // Output MUX: init module has priority until initialization completes
    // =========================================================================
    always_comb begin
        if (!init_done) begin
            lcd_data   = init_lcd_data;
            lcd_rs_pin = init_lcd_rs;
            lcd_rw_pin = init_lcd_rw;
            lcd_e_pin  = init_lcd_e;
        end else begin
            lcd_data   = ctrl_data;
            lcd_rs_pin = ctrl_rs;
            lcd_rw_pin = ctrl_rw;
            lcd_e_pin  = ctrl_e;
        end
    end

    // busy while init is running or a write sequence is in progress
    assign busy = (state != S_IDLE);

endmodule
