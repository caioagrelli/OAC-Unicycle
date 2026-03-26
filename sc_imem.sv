// =============================================================================
// sc_imem.sv
// Instruction Memory - single-cycle RISC-V
//
// Capacity  : 256 words x 32 bits = 1 KB
// Technology: LUTRAM / MLAB (inferido pelo Quartus a partir da descrição
//             comportamental com leitura assíncrona)
// Init file : program.mif  (carregado via atributo ram_init_file)
//
// -- Leitura assíncrona -------------------------------------------------------
//   O array é lido combinatoriamente (assign instr = mem[addr]).
//   Sem clock no caminho de leitura: o Quartus infere MLAB ou células de
//   lógica, não M9K (que exige endereço registrado).
//
//   O caminho crítico passa a usar o período completo de 20 ns:
//     posedge → PC → mem[addr] → decode → regfile → ALU → ... → posedge
//
// -- Mapeamento de endereço ---------------------------------------------------
//   PC é endereço de byte (incrementa de 4).
//   Endereço de palavra = pc[9:2] (8 bits, seleciona 1 de 256 posições).
// =============================================================================

`timescale 1ns / 1ps

module sc_imem (
    input  logic [7:0]  addr,    // Word address: connect pc[9:2]
    output logic [31:0] instr    // 32-bit instruction word (combinatorial)
);

    logic [31:0] mem [0:255];

    initial $readmemh("program.hex", mem);

    assign instr = mem[addr];

endmodule
