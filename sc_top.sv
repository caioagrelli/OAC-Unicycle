// =============================================================================
// sc_top.sv
// Top-level module - single-cycle RISC-V with HD44780 LCD controller
//
// Hierarchy:
//   sc_top
//   ├── sc_cpu          — RISC-V CPU (control + datapath)
//   │   ├── sc_control
//   │   └── sc_datapath
//   │       ├── sc_imem, sc_regfile, sc_sign_ext
//   │       ├── sc_alu_ctrl, sc_alu
//   │       └── sc_dmem  (exposes MMIO signals)
//   └── sc_lcd_ctrl     — HD44780 LCD controller
//       └── sc_lcd_init
//
// Target board: DE2-115 (Intel Cyclone IV E, 50 MHz clock)
//   CLOCK_50  -> clk
//   KEY[0]    -> rst_n    (active-low push-button reset)
//   GPIO[7:0] -> lcd_data (or dedicated LCD header)
//   GPIO[8]   -> lcd_rs_pin
//   GPIO[9]   -> lcd_rw_pin
//   GPIO[10]  -> lcd_e_pin
// =============================================================================

`timescale 1ns / 1ps

module sc_top (
    input  logic        clk,
    input  logic        rst_n,    // active-low reset (KEY[0] on DE2-115)
    output logic [31:0] PC,       // current PC (SignalTap / testbench)

    // -------------------------------------------------------------------------
    // Physical LCD interface (HD44780, 8-bit mode)
    // -------------------------------------------------------------------------
    output logic [7:0]  lcd_data,    // parallel data bus
    output logic        lcd_rs_pin,  // register select (0=IR, 1=DR)
    output logic        lcd_rw_pin,  // read/write (always driven 0 = write)
    output logic        lcd_e_pin    // enable pulse
);

    // -------------------------------------------------------------------------
    // MMIO wires: sc_cpu -> sc_lcd_ctrl
    // -------------------------------------------------------------------------
    logic       lcd_valid;
    logic       lcd_rs;
    logic [7:0] lcd_byte;

    // -------------------------------------------------------------------------
    // CPU
    // -------------------------------------------------------------------------
    sc_cpu cpu (
        .clk       (clk),
        .rst_n     (rst_n),
        .PC        (PC),
        .lcd_valid (lcd_valid),
        .lcd_rs    (lcd_rs),
        .lcd_byte  (lcd_byte)
    );

    // -------------------------------------------------------------------------
    // LCD Controller
    // rst_n is active-low; sc_lcd_ctrl uses active-high rst
    // -------------------------------------------------------------------------
    sc_lcd_ctrl lcd_ctrl (
        .clk        (clk),
        .rst        (~rst_n),
        .lcd_valid  (lcd_valid),
        .lcd_rs     (lcd_rs),
        .lcd_byte   (lcd_byte),
        .lcd_data   (lcd_data),
        .lcd_rs_pin (lcd_rs_pin),
        .lcd_rw_pin (lcd_rw_pin),
        .lcd_e_pin  (lcd_e_pin),
        .busy       ()            // unconnected for now
    );

endmodule
