# ⚙️ RISC-V Single-Cycle Processor — Unidade de Controle

<div align="center">

![SystemVerilog](https://img.shields.io/badge/SystemVerilog-HDL-blue?style=for-the-badge)
![UFPE](https://img.shields.io/badge/UFPE-CIn-red?style=for-the-badge)
![Status](https://img.shields.io/badge/status-acadêmico-lightgrey?style=for-the-badge)
![RISC-V](https://img.shields.io/badge/ISA-RISC--V-green?style=for-the-badge)

**Projeto acadêmico desenvolvido para a disciplina de Laboratório de Organização e Arquitetura de Computadores (CIN0012) — CIn/UFPE (2026)**

</div>

---

## 📌 Sobre o Projeto

Implementação da **Unidade de Controle** de um processador **RISC-V monociclo** em **SystemVerilog**, como parte do Laboratório 05 da disciplina CIN0012.

O módulo `sc_control` foi desenvolvido com foco em:
- Decodificação do **Opcode** para gerar sinais de controle corretos
- Suporte às instruções **R-type, Load (lw), Store (sw) e Branch (beq)**
- Defaults seguros para opcodes não reconhecidos, evitando efeitos colaterais
- Separação clara entre **lógica de controle** e **datapath**, seguindo a arquitetura de Patterson & Hennessy

---

## 📁 Estrutura do Projeto

```
RISC-V-SINGLE-CYCLE-PROCESSOR/
├── modelsim/
│   ├── data.mif
│   └── program.mif
├── sc_alu_ctrl.sv
├── sc_alu.sv
├── sc_control.sv          # ← Arquivo implementado nesta atividade
├── sc_cpu_tb.sv
├── sc_cpu.sv
├── sc_datapath.sv
├── sc_dmem.sv
├── sc_imem.sv
├── sc_regfile.sv
├── sc_sign_ext.sv
├── sc_top.sv
└── README.md
```

| Arquivo | Descrição |
|---------|-----------|
| [`sc_control.sv`](sc_control.sv) | **Unidade de Controle — implementada nesta atividade** |
| [`sc_alu_ctrl.sv`](sc_alu_ctrl.sv) | Controle da ALU (decodifica Funct3/Funct7) |
| [`sc_alu.sv`](sc_alu.sv) | Unidade Lógico-Aritmética |
| [`sc_datapath.sv`](sc_datapath.sv) | Datapath do processador |
| [`sc_cpu.sv`](sc_cpu.sv) | Integração entre controle e datapath |
| [`sc_cpu_tb.sv`](sc_cpu_tb.sv) | Testbench para simulação |
| [`sc_dmem.sv`](sc_dmem.sv) | Memória de dados |
| [`sc_imem.sv`](sc_imem.sv) | Memória de instruções |
| [`sc_regfile.sv`](sc_regfile.sv) | Banco de registradores |
| [`sc_sign_ext.sv`](sc_sign_ext.sv) | Extensão de sinal |
| [`sc_top.sv`](sc_top.sv) | Top-level do projeto |

---

## 🎮 Entradas e Saídas — `sc_control`

### Entrada

| Sinal     | Largura | Descrição |
|-----------|---------|-----------|
| `Opcode`  | 7 bits  | Campo `[6:0]` da instrução RISC-V |

### Saídas

| Sinal      | Largura | Descrição |
|------------|---------|-----------|
| `ALUSrc`   | 1 bit   | `0` = usa `rs2`; `1` = usa imediato |
| `MemtoReg` | 1 bit   | `1` = dado da memória vai pro registrador |
| `RegWrite` | 1 bit   | `1` = escrita habilitada no banco de reg. |
| `MemRead`  | 1 bit   | `1` = leitura de memória habilitada |
| `MemWrite` | 1 bit   | `1` = escrita de memória habilitada |
| `Branch`   | 1 bit   | `1` = instrução de desvio condicional |
| `ALUOp`    | 2 bits  | Operação da ALU: `00`=ADD, `01`=SUB, `10`=R-type |

---

## 🔢 Instruções Suportadas

| Tipo    | Opcode        | `ALUSrc` | `RegWrite` | `MemRead` | `MemWrite` | `Branch` | `ALUOp` |
|---------|---------------|:--------:|:----------:|:---------:|:----------:|:--------:|:-------:|
| R-type  | `7'b0110011`  | `0`      | `1`        | `0`       | `0`        | `0`      | `10`    |
| Load    | `7'b0000011`  | `1`      | `1`        | `1`       | `0`        | `0`      | `00`    |
| Store   | `7'b0100011`  | `1`      | `0`        | `0`       | `1`        | `0`      | `00`    |
| Branch  | `7'b1100011`  | `0`      | `0`        | `0`       | `0`        | `1`      | `01`    |

---

## 💻 Código — `sc_control.sv`

```systemverilog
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
                ALUSrc   = 1'b0;
                MemtoReg = 1'b0;
                RegWrite = 1'b1;
                MemRead  = 1'b0;
                MemWrite = 1'b0;
                Branch   = 1'b0;
                ALUOp    = 2'b10;
            end
            LOAD: begin
                ALUSrc   = 1'b1;
                MemtoReg = 1'b1;
                RegWrite = 1'b1;
                MemRead  = 1'b1;
                MemWrite = 1'b0;
                Branch   = 1'b0;
                ALUOp    = 2'b00;
            end
            STORE: begin
                ALUSrc   = 1'b1;
                MemtoReg = 1'b0;
                RegWrite = 1'b0;
                MemRead  = 1'b0;
                MemWrite = 1'b1;
                Branch   = 1'b0;
                ALUOp    = 2'b00;
            end
            BRANCH: begin
                ALUSrc   = 1'b0;
                MemtoReg = 1'b0;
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
```

---

## ⚙️ Principais Conceitos Utilizados

| Conceito | Aplicação no Projeto |
|----------|----------------------|
| `always_comb` + `case` | Lógica combinacional pura para decodificação do Opcode |
| Safe defaults | Todos os sinais iniciam em `0` — evita comportamento indefinido |
| `localparam` | Mapeamento legível dos opcodes RISC-V |
| Separação controle/datapath | `sc_control` gera sinais; `sc_datapath` executa o fluxo de dados |
| `ALUOp` de 2 bits | Passa a decisão final de operação para o `sc_alu_ctrl` |

---

## 🖥️ Simulação no ModelSim

Para rodar a simulação:

```bash
# Compilar todos os arquivos
vlog -sv *.sv

# Executar o testbench
vsim work.sc_cpu_tb

# Adicionar ondas e rodar
add wave -r /*
run -all
```

---

## 📸 Resultado da Simulação

![Simulação ModelSim](img/simulation.png)

A simulação foi executada no **ModelSim** com `run -all` e todos os 40 pontos de verificação foram validados com sucesso contra o arquivo de referência (*golden file*):

```
=== PASS: all 40 lines match ===
Time: 450 ns   Iteration: 1   Instance: /sc_cpu_tb
```

### 🔍 Análise dos ciclos

**Instruções R-type e Load — escrita em registradores (ciclos 1–8):**

| Ciclo | Registrador | Valor (hex) | Decimal |
|-------|-------------|-------------|---------|
| 1     | `x1`        | `00000005`  | 5       |
| 2     | `x2`        | `00000003`  | 3       |
| 3     | `x3`        | `00000008`  | **8 = 5 + 3** ✅ |
| 4     | `x4`        | `00000002`  | 2       |
| 5     | `x5`        | `00000001`  | 1       |
| 6     | `x6`        | `00000007`  | 7       |
| 7     | `x7`        | `00000001`  | 1       |
| 8     | `x8`        | `00000000`  | 0       |

**Instruções Store — escrita na memória (ciclos 9–14):**

| Ciclo | Endereço    | Valor (hex) |
|-------|-------------|-------------|
| 9     | `[word 02]` | `00000008`  |
| 10    | `[word 03]` | `00000002`  |
| 11    | `[word 04]` | `00000001`  |
| 12    | `[word 05]` | `00000007`  |
| 13    | `[word 06]` | `00000001`  |
| 14    | `[word 07]` | `00000000`  |

**Instrução Load após branch (ciclo 16):**

| Ciclo | Registrador | Valor (hex) | Observação |
|-------|-------------|-------------|------------|
| 16    | `x9`        | `00000008`  | **lw** carrega da memória — desvio executado corretamente ✅ |

> O salto do ciclo 14 para o ciclo 16 (sem ciclo 15) confirma que a instrução **`beq` foi tomada corretamente**, alterando o PC e pulando uma instrução — evidência direta de que o sinal `Branch` e o `ALUOp=01` da unidade de controle funcionaram como esperado.

---

## 🚨 Tratamento de Casos Especiais

| Situação | Comportamento |
|----------|---------------|
| Opcode não reconhecido | Todos os sinais ficam em `0` — nenhum efeito colateral |
| Branch não tomado | `Branch=1`, mas o PC só desvia se `zero=1` na ALU |
| Store/Branch sem `RegWrite` | `MemtoReg` é *don't care* — sem escrita no banco |

---

## 👥 Integrantes

| Nome          | E-mail               |
|---------------|----------------------|
| Caio Agrelli  | caarr@cin.ufpe.br    |
| Lucas David   | ldlf@cin.ufpe.br     |
| João Gustavo  | jggp@cin.ufpe.br     |
| Thales Afonso | tadg@cin.ufpe.br     |

---

## 🏫 Contexto Acadêmico

| Campo       | Informação                                               |
|-------------|----------------------------------------------------------|
| Disciplina  | Laboratório de Organização e Arquitetura de Computadores |
| Atividade   | Laboratório 05 — Implementação Monociclo do RISC-V       |
| Instituição | Centro de Informática – UFPE (CIn)                       |
| Professores | Edna Barros e Victor Medeiros                            |
| Linguagem   | SystemVerilog (HDL)                                      |
| Ano         | 2026                                                     |