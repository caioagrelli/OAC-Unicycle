// =============================================================================
// sc_imem.sv
// Instruction Memory - single-cycle RISC-V
//
// Capacity  : 256 words x 32 bits = 1 KB
// Technology: Altera altsyncram (ROM_1PORT)
// Init file : program.mif  (32-bit word format, HEX radix)
//
// -- ~clk timing trick --------------------------------------------------------
//   The address is registered on the FALLING edge of clk (clock0 = ~clk).
//   The read output is UNREGISTERED, so the instruction word is available
//   combinatorially right after the falling edge and stable before the next
//   rising edge.
//
//   Timing view (50 MHz, T=20 ns):
//     posedge (PC updated) → negedge (addr captured by M9K) →
//     instr available combinatorially → decode → regfile → ALU → ... → posedge
//
//   The full 20 ns period is available for the rest of the datapath.
//
// -- Address mapping ----------------------------------------------------------
//   PC is a byte address (increments by 4).
//   Word address = pc[9:2] (8 bits, selects 1 of 256 locations).
// =============================================================================

`timescale 1ns / 1ps

module sc_imem (
    input  logic        clk,
    input  logic [7:0]  addr,    // Word address: connect pc[9:2]
    output logic [31:0] instr    // 32-bit instruction word
);

    wire [31:0] q_a;
    assign instr = q_a;

    altsyncram #(
        .operation_mode         ("ROM"),
        .width_a                (32),
        .widthad_a              (8),
        .numwords_a             (256),
        .outdata_reg_a          ("UNREGISTERED"),
        .outdata_aclr_a         ("NONE"),
        .init_file              ("program.mif"),
        .power_up_uninitialized ("FALSE"),
        .intended_device_family ("Cyclone IV E"),
        .lpm_type               ("altsyncram"),
        .clock_enable_input_a   ("BYPASS"),
        .clock_enable_output_a  ("BYPASS")
    ) altsyncram_imem (
        // --- Port A: read ---
        .address_a      (addr),
        .q_a            (q_a),
        // --- Clock: falling edge ---
        .clock0         (~clk),
        // --- Unused ports ---
        .aclr0          (1'b0),
        .addressstall_a (1'b0),
        .byteena_a      (1'b1),
        .clock1         (1'b1),
        .clocken0       (1'b1),         .clocken1       (1'b1),
        .clocken2       (1'b1),         .clocken3       (1'b1),
        .data_a         (32'hFFFFFFFF),
        .rden_a         (1'b1),
        .wren_a         (1'b0),
        .aclr1          (1'b0),
        .address_b      (1'b1),
        .addressstall_b (1'b0),
        .byteena_b      (1'b1),
        .data_b         (1'b1),
        .rden_b         (1'b1),
        .wren_b         (1'b0),
        .eccstatus      (),             .q_b            ()
    );

endmodule
