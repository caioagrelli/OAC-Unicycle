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
// =============================================================================

`timescale 1ns / 1ps

module sc_dmem (
    input  logic        clk,
    input  logic        MemWrite,    // 1 = write WriteData to addr (SW)
    input  logic [7:0]  addr,        // Word address: connect alu_result[9:2]
    input  logic [31:0] WriteData,   // Data to write (rs2 value)
    output logic [31:0] ReadData     // Data read from memory
);

    // -------------------------------------------------------------------------
    // altsyncram: data memory
    // -------------------------------------------------------------------------
    wire [31:0] q_b;
    assign ReadData = q_b;

    altsyncram #(
        .operation_mode                     ("DUAL_PORT"),
        .width_a                            (32),
        .widthad_a                          (8),
        .numwords_a                         (256),
        .width_b                            (32),
        .widthad_b                          (8),
        .numwords_b                         (256),
        .outdata_reg_b                      ("UNREGISTERED"),
        .address_reg_b                      ("CLOCK0"),
        .outdata_aclr_b                     ("NONE"),
        .address_aclr_b                     ("NONE"),
        .read_during_write_mode_mixed_ports ("DONT_CARE"),
        .init_file                          ("data.mif"),
        .power_up_uninitialized             ("FALSE"),
        .intended_device_family             ("Cyclone IV E"),
        .lpm_type                           ("altsyncram"),
        .clock_enable_input_a               ("BYPASS"),
        .clock_enable_input_b               ("BYPASS"),
        .clock_enable_output_b              ("BYPASS")
    ) altsyncram_dmem (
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

endmodule
