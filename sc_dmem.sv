// =============================================================================
// sc_dmem.sv
// Data Memory with memory-mapped I/O - single-cycle RISC-V
//
// Capacity  : 256 words x 32 bits = 1 KB (word-aligned, LW/SW only)
// Technology: Altera altsyncram (Dual-Port)
// Init file : data.mif  (32-bit word format, HEX radix)
//
// -- ~clk timing trick --------------------------------------------------------
//   Same convention as sc_imem.sv and the existing pipeline memory modules.
//   Both write (Port A) and read (Port B) are clocked on the falling edge.
//   The read output is UNREGISTERED, so data is available combinatorially
//   right after the falling edge and stable before the next rising edge.
//
// -- Address mapping ----------------------------------------------------------
//   ALU computes a byte address; the word address is alu_result[9:2].
//   Only word-aligned LW/SW are supported (Section 4.4 subset).
//
//   Word addresses 0x00..0xFD : regular data memory (backed by altsyncram)
//   Word address   0xFE       : MMIO_LCD_CMD   (byte address 0x3F8)
//   Word address   0xFF       : MMIO_LCD_DATA  (byte address 0x3FC)
//
// -- MMIO write protocol ------------------------------------------------------
//   A SW instruction targeting a MMIO address does NOT write to altsyncram.
//   Instead, it asserts lcd_valid and presents lcd_rs and lcd_byte to the
//   LCD controller.
//
//   lcd_valid is a LEVEL signal: it is combinatorially derived from MemWrite
//   and is high for the full half-cycle that MemWrite is asserted.
//   The LCD controller (sc_lcd_ctrl) must sample on the FALLING edge of clk,
//   which is the same edge used by altsyncram to capture writes.
//
//   Mapping to HD44780U interface:
//     MMIO_LCD_CMD  -> lcd_rs = 0  (Instruction Register, e.g. clear, cursor)
//     MMIO_LCD_DATA -> lcd_rs = 1  (Data Register, ASCII character to display)
//
//   Assembly usage example:
//     sw  x1, 0x3F8(x0)   -- send x1[7:0] as LCD command  (RS=0)
//     sw  x2, 0x3FC(x0)   -- send x2[7:0] as LCD data     (RS=1)
// =============================================================================

`timescale 1ns / 1ps

module sc_dmem (
    input  logic        clk,
    input  logic        MemWrite,    // 1 = write WriteData to addr (SW)
    input  logic [7:0]  addr,        // Word address: connect alu_result[9:2]
    input  logic [31:0] WriteData,   // Data to write (rs2 value)
    output logic [31:0] ReadData,    // Data read from memory
    // -------------------------------------------------------------------------
    // MMIO interface: LCD controller (HD44780U)
    // -------------------------------------------------------------------------
    output logic        lcd_valid,   // Level: 1 while a MMIO write is in progress
    output logic        lcd_rs,      // 0 = command (RS=0), 1 = data (RS=1)
    output logic [7:0]  lcd_byte     // Byte sent to the LCD (WriteData[7:0])
);

    // -------------------------------------------------------------------------
    // MMIO address constants (word addresses)
    // -------------------------------------------------------------------------
    localparam MMIO_LCD_CMD  = 8'hFE;  // byte addr 0x3F8: LCD instruction register
    localparam MMIO_LCD_DATA = 8'hFF;  // byte addr 0x3FC: LCD data register

    // -------------------------------------------------------------------------
    // MMIO decode
    //   is_mmio: asserted when addr targets one of the two LCD registers
    //   Gating wren_a with ~is_mmio prevents spurious writes to altsyncram
    //   at addresses 0xFE/0xFF when the CPU is actually targeting the LCD.
    // -------------------------------------------------------------------------
    logic is_mmio;
    assign is_mmio = (addr == MMIO_LCD_CMD) || (addr == MMIO_LCD_DATA);

    // -------------------------------------------------------------------------
    // MMIO outputs (combinatorial, sampled by the LCD controller on ~clk edge)
    // -------------------------------------------------------------------------
    assign lcd_valid = MemWrite & is_mmio;
    assign lcd_rs    = (addr == MMIO_LCD_DATA);  // 0=cmd, 1=data
    assign lcd_byte  = WriteData[7:0];           // LCD uses only the low byte

    // -------------------------------------------------------------------------
    // altsyncram: regular data memory
    // Write enable is masked for MMIO addresses.
    // -------------------------------------------------------------------------
    wire [31:0] q_b;
    assign ReadData = q_b;

    altsyncram altsyncram_dmem (
        // --- Port A: write (masked for MMIO) ---
        .address_a      (addr),
        .data_a         (WriteData),
        .wren_a         (MemWrite & ~is_mmio),
        // --- Port B: read ---
        .address_b      (addr),
        .q_b            (q_b),
        // --- Clock: falling edge ---
        .clock0         (~clk),
        // --- Unused ports ---
        .aclr0          (1'b0),         .aclr1          (1'b0),
        .addressstall_a (1'b0),         .addressstall_b (1'b0),
        .byteena_a      (1'b1),         .byteena_b      (1'b1),
        .clock1         (1'b1),
        .clocken0       (1'b1),         .clocken1       (1'b1),
        .clocken2       (1'b1),         .clocken3       (1'b1),
        .data_b         (32'hFFFFFFFF),
        .rden_a         (1'b1),         .rden_b         (1'b1),
        .wren_b         (1'b0),
        .eccstatus      (),             .q_a            ()
    );

    defparam
        altsyncram_dmem.operation_mode                     = "DUAL_PORT",
        altsyncram_dmem.width_a                            = 32,
        altsyncram_dmem.widthad_a                          = 8,
        altsyncram_dmem.numwords_a                         = 256,
        altsyncram_dmem.width_b                            = 32,
        altsyncram_dmem.widthad_b                          = 8,
        altsyncram_dmem.numwords_b                         = 256,
        altsyncram_dmem.outdata_reg_b                      = "UNREGISTERED",
        altsyncram_dmem.address_reg_b                      = "CLOCK0",
        altsyncram_dmem.outdata_aclr_b                     = "NONE",
        altsyncram_dmem.address_aclr_b                     = "NONE",
        altsyncram_dmem.read_during_write_mode_mixed_ports = "DONT_CARE",
        altsyncram_dmem.init_file                          = "data.mif",
        altsyncram_dmem.power_up_uninitialized             = "FALSE",
        altsyncram_dmem.intended_device_family             = "Cyclone IV E",
        altsyncram_dmem.lpm_type                           = "altsyncram",
        altsyncram_dmem.clock_enable_input_a               = "BYPASS",
        altsyncram_dmem.clock_enable_input_b               = "BYPASS",
        altsyncram_dmem.clock_enable_output_b              = "BYPASS";

endmodule
