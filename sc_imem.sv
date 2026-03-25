// =============================================================================
// sc_imem.sv
// Instruction Memory - single-cycle RISC-V
//
// Capacity  : 256 words x 32 bits = 1 KB
// Technology: Altera altsyncram (Dual-Port, ROM behavior)
// Init file : program.mif  (32-bit word format, HEX radix)
//
// -- ~clk timing trick (same convention used in the existing pipeline) --------
//
//   The memory is clocked on the FALLING edge (~clk = clock0).
//   The read address (word-aligned PC) is registered at the falling edge.
//   The output is UNREGISTERED (combinatorial from the internal address register).
//
//   Timeline per clock cycle:
//     posedge clk  -> PC register updates to pc_next
//     negedge clk  -> altsyncram samples pc[9:2] into its address register
//     after negedge -> instr output reflects mem[pc[9:2]] immediately
//     before posedge -> instr is stable: datapath computes next state
//     posedge clk  -> register file write, PC update committed
//
//   This gives a full half-cycle for instruction fetch and a full half-cycle
//   for the rest of the combinatorial datapath (decode, ALU, memory, mux).
//
// -- Address mapping ----------------------------------------------------------
//   PC is a byte address (increments by 4).
//   Word address sent to the memory = pc[9:2] (8-bit, selects 1 of 256 words).
// =============================================================================

`timescale 1ns / 1ps

module sc_imem (
    input  logic       clk,
    input  logic [7:0] addr,    // Word address: connect pc[9:2]
    output logic [31:0] instr   // 32-bit instruction word
);

    wire [31:0] q_b;
    assign instr = q_b;

    altsyncram altsyncram_imem (
        // --- Port A: write (tied off -> ROM behavior) ---
        .address_a      (8'b0),
        .data_a         (32'b0),
        .wren_a         (1'b0),
        // --- Port B: read ---
        .address_b      (addr),
        .q_b            (q_b),
        // --- Clock: falling edge ---
        .clock0         (~clk),
        // --- Unused ports (required by altsyncram) ---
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
        altsyncram_imem.operation_mode                     = "DUAL_PORT",
        altsyncram_imem.width_a                            = 32,
        altsyncram_imem.widthad_a                          = 8,
        altsyncram_imem.numwords_a                         = 256,
        altsyncram_imem.width_b                            = 32,
        altsyncram_imem.widthad_b                          = 8,
        altsyncram_imem.numwords_b                         = 256,
        // Output is NOT registered: data appears immediately after negedge
        altsyncram_imem.outdata_reg_b                      = "UNREGISTERED",
        // Read address IS registered on clock0 (the falling edge)
        altsyncram_imem.address_reg_b                      = "CLOCK0",
        altsyncram_imem.outdata_aclr_b                     = "NONE",
        altsyncram_imem.address_aclr_b                     = "NONE",
        altsyncram_imem.read_during_write_mode_mixed_ports = "DONT_CARE",
        // MIF initialization file
        altsyncram_imem.init_file                          = "program.mif",
        altsyncram_imem.power_up_uninitialized             = "FALSE",
        altsyncram_imem.intended_device_family             = "Cyclone IV E",
        altsyncram_imem.lpm_type                           = "altsyncram",
        altsyncram_imem.clock_enable_input_a               = "BYPASS",
        altsyncram_imem.clock_enable_input_b               = "BYPASS",
        altsyncram_imem.clock_enable_output_b              = "BYPASS";

endmodule
