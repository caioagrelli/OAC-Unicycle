// =============================================================================
// sc_dmem.sv
// Data Memory - single-cycle RISC-V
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
// -- Write behavior -----------------------------------------------------------
//   MemWrite is asserted by the control unit only for SW instructions.
//   The write happens at the falling edge when MemWrite = 1.
//   Both read and write use the same address (addr), which corresponds to
//   the Altera "simple dual-port" mode where A=write and B=read.
// =============================================================================

`timescale 1ns / 1ps

module sc_dmem (
    input  logic        clk,
    input  logic        MemWrite,   // 1 = write WriteData to addr (SW)
    input  logic [7:0]  addr,       // Word address: connect alu_result[9:2]
    input  logic [31:0] WriteData,  // Data to write (rs2 value)
    output logic [31:0] ReadData    // Data read from memory
);

    wire [31:0] q_b;
    assign ReadData = q_b;

    altsyncram altsyncram_dmem (
        // --- Port A: write ---
        .address_a      (addr),
        .data_a         (WriteData),
        .wren_a         (MemWrite),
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
