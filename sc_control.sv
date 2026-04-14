`timescale 1ns / 1ps

module sc_control (
    input  logic [6:0] Opcode,
    output logic       ALUSrc,
    output logic       MemtoReg,
    output logic       RegWrite,
    output logic       MemRead,
    output logic       MemWrite,
    output logic       Branch,
    output logic [1:0] ALUOp
);

    localparam R_TYPE = 7'b0110011; // add, sub, and, or, slt
    localparam LOAD   = 7'b0000011; // lw
    localparam STORE  = 7'b0100011; // sw
    localparam BRANCH = 7'b1100011; // beq

    always_comb begin
        // Safe defaults: no side effects for unrecognized opcodes
        ALUSrc   = 1'b0;
        MemtoReg = 1'b0;
        RegWrite = 1'b0;
        MemRead  = 1'b0;
        MemWrite = 1'b0;
        Branch   = 1'b0;
        ALUOp    = 2'b00;

        case (Opcode)
            R_TYPE: begin
                // ALUSrc=0 (usa rs2), RegWrite=1, ALUOp=10 (decodifica via Funct3/7)
                ALUSrc   = 1'b0;
                MemtoReg = 1'b0;
                RegWrite = 1'b1;
                MemRead  = 1'b0;
                MemWrite = 1'b0;
                Branch   = 1'b0;
                ALUOp    = 2'b10;
            end

            LOAD: begin
                // ALUSrc=1 (imm), MemtoReg=1, RegWrite=1, MemRead=1, ALUOp=00 (ADD)
                ALUSrc   = 1'b1;
                MemtoReg = 1'b1;
                RegWrite = 1'b1;
                MemRead  = 1'b1;
                MemWrite = 1'b0;
                Branch   = 1'b0;
                ALUOp    = 2'b00;
            end

            STORE: begin
                // ALUSrc=1 (imm), MemWrite=1, ALUOp=00 (ADD)
                ALUSrc   = 1'b1;
                MemtoReg = 1'b0; // don't care, RegWrite=0
                RegWrite = 1'b0;
                MemRead  = 1'b0;
                MemWrite = 1'b1;
                Branch   = 1'b0;
                ALUOp    = 2'b00;
            end

            BRANCH: begin
                // ALUSrc=0 (usa rs2), Branch=1, ALUOp=01 (SUB p/ comparação)
                ALUSrc   = 1'b0;
                MemtoReg = 1'b0; // don't care, RegWrite=0
                RegWrite = 1'b0;
                MemRead  = 1'b0;
                MemWrite = 1'b0;
                Branch   = 1'b1;
                ALUOp    = 2'b01;
            end

            default: ; // sinais permanecem nos defaults seguros
        endcase
    end

endmodule