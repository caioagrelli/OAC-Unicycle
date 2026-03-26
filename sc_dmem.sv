// =============================================================================
// sc_dmem.sv
// Data Memory with memory-mapped I/O - single-cycle RISC-V
//
// Capacity  : 256 words x 32 bits = 1 KB (word-aligned, LW/SW only)
// Technology: LUTRAM / MLAB (inferido pelo Quartus a partir da descrição
//             comportamental com leitura assíncrona)
// Init file : data.mif  (carregado via atributo ram_init_file)
//
// -- Leitura assíncrona, escrita síncrona -------------------------------------
//   Leitura (LW) : assign ReadData = mem[addr]  — combinacional, sem clock.
//   Escrita (SW) : always_ff posedge clk         — registrada na borda de subida.
//
//   Sem clock no caminho de leitura: o Quartus infere MLAB / LUTRAM.
//   O período completo (20 ns) fica disponível para o caminho LW:
//     posedge → imem → decode → regfile → ALU → mem[alu_result] → mux → posedge
//
// -- Mapeamento de endereços --------------------------------------------------
//   alu_result é endereço de byte; endereço de palavra = alu_result[9:2].
//   Apenas LW/SW word-aligned são suportados (subconjunto §4.4).
//
//   Word addresses 0x00..0xFD : memória de dados regular
//   Word address   0xFE       : MMIO_LCD_CMD   (byte address 0x3F8)
//   Word address   0xFF       : MMIO_LCD_DATA  (byte address 0x3FC)
//
// -- Protocolo MMIO -----------------------------------------------------------
//   SW para endereço MMIO não grava no array de memória.
//   Em vez disso, afirma lcd_valid e apresenta lcd_rs e lcd_byte ao
//   controlador do LCD (sc_lcd_ctrl), que amostra na borda de subida do clk.
//
//   Mapping to HD44780U interface:
//     MMIO_LCD_CMD  -> lcd_rs = 0  (Instruction Register: clear, cursor...)
//     MMIO_LCD_DATA -> lcd_rs = 1  (Data Register: ASCII character)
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
    output logic [31:0] ReadData,    // Data read from memory (combinatorial)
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
    localparam MMIO_LCD_CMD  = 8'hFE;  // byte addr 0x3F8
    localparam MMIO_LCD_DATA = 8'hFF;  // byte addr 0x3FC

    // -------------------------------------------------------------------------
    // MMIO decode (combinatorial)
    // -------------------------------------------------------------------------
    logic is_mmio;
    assign is_mmio = (addr == MMIO_LCD_CMD) || (addr == MMIO_LCD_DATA);

    // -------------------------------------------------------------------------
    // MMIO outputs (combinatorial — amostrados pelo sc_lcd_ctrl no posedge)
    // -------------------------------------------------------------------------
    assign lcd_valid = MemWrite & is_mmio;
    assign lcd_rs    = (addr == MMIO_LCD_DATA);
    assign lcd_byte  = WriteData[7:0];

    // -------------------------------------------------------------------------
    // Memory array — LUTRAM / MLAB (leitura assíncrona, escrita síncrona)
    // O atributo ram_init_file carrega o conteúdo inicial do arquivo MIF.
    // O Quartus infere MLAB porque a leitura é combinacional (sem clock).
    // -------------------------------------------------------------------------
    logic [31:0] mem [0:255];

    initial $readmemh("data.hex", mem);

    // Leitura assíncrona
    assign ReadData = mem[addr];

    // Escrita síncrona (borda de subida); ignorada para endereços MMIO
    always_ff @(posedge clk) begin
        if (MemWrite && !is_mmio)
            mem[addr] <= WriteData;
    end

endmodule
