// =============================================================================
// sc_top.sv
// Top-level module - single-cycle RISC-V (Section 4.4 - Patterson & Hennessy)
//
// Connects the main control unit (sc_control) to the datapath (sc_datapath).
// The opcode flows from the datapath to the control unit; the control signals
// flow from the control unit back into the datapath.
//
// Supported instructions:
//   add  sub  and  or  slt   (R-type, opcode 0110011)
//   lw                       (I-type, opcode 0000011)
//   sw                       (S-type, opcode 0100011)
//   beq                      (B-type, opcode 1100011)
//
// Target board: DE2-115 (Intel Cyclone IV E, 50 MHz clock)
//   CLOCK_50 -> clk
//   KEY[0]   -> rst_n   (active-low push-button reset)
//   LEDR     -> PC[9:0] (optional: show PC on LEDs for debugging)
// =============================================================================

`timescale 1ns / 1ps

module sc_top (
    input  logic        clk,
    input  logic        rst_n,
    output logic [31:0] PC      // Current PC (for SignalTap or testbench)
);

    // -------------------------------------------------------------------------
    // Control signals (opcode -> control unit -> datapath)
    // -------------------------------------------------------------------------
    logic [6:0] opcode;
    logic       ALUSrc;
    logic       MemtoReg;
    logic       RegWrite;
    logic       MemRead;
    logic       MemWrite;
    logic       Branch;
    logic [1:0] ALUOp;

    // -------------------------------------------------------------------------
    // Control Unit
    // Reads opcode from the datapath and produces all control signals
    // -------------------------------------------------------------------------
    sc_control ctrl (
        .Opcode   (opcode),
        .ALUSrc   (ALUSrc),
        .MemtoReg (MemtoReg),
        .RegWrite (RegWrite),
        .MemRead  (MemRead),
        .MemWrite (MemWrite),
        .Branch   (Branch),
        .ALUOp    (ALUOp)
    );

    // -------------------------------------------------------------------------
    // Datapath
    // Executes one instruction per clock cycle
    // -------------------------------------------------------------------------
    sc_datapath datapath (
        .clk      (clk),
        .rst_n    (rst_n),
        .ALUSrc   (ALUSrc),
        .MemtoReg (MemtoReg),
        .RegWrite (RegWrite),
        .MemRead  (MemRead),
        .MemWrite (MemWrite),
        .Branch   (Branch),
        .ALUOp    (ALUOp),
        .Opcode   (opcode),
        .PC       (PC)
    );

endmodule
