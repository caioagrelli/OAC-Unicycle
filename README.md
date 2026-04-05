# RISC-V Single-Cycle Processor

Implementação em SystemVerilog de um processador RISC-V de ciclo único, baseada no Capítulo 4 de *Patterson & Hennessy — Computer Organization and Design (RISC-V Edition)*. Alvo: placa **DE2-115** (Intel Cyclone IV E, EP4CE115F29C7, 50 MHz).

---

## Instruções suportadas

| Tipo   | Instrução | Opcode    | Funct3 | Funct7   |
|--------|-----------|-----------|--------|----------|
| R-type | `add`     | `0110011` | `000`  | `0000000`|
| R-type | `sub`     | `0110011` | `000`  | `0100000`|
| R-type | `and`     | `0110011` | `111`  | `0000000`|
| R-type | `or`      | `0110011` | `110`  | `0000000`|
| R-type | `slt`     | `0110011` | `010`  | `0000000`|
| I-type | `lw`      | `0000011` | `010`  | —        |
| S-type | `sw`      | `0100011` | `010`  | —        |
| B-type | `beq`     | `1100011` | `000`  | —        |

---

## Arquitetura

```
sc_top
└── sc_cpu
    ├── sc_control      — Unidade de controle principal (decodifica opcode)
    └── sc_datapath
        ├── sc_imem     — Memória de instruções (256 × 32 bits, program.mif)
        ├── sc_regfile  — Banco de registradores (32 × 32 bits)
        ├── sc_sign_ext — Extensor de sinal (formatos I, S, B)
        ├── sc_alu_ctrl — Controle da ALU (ALUOp + Funct3/Funct7 → Operation)
        ├── sc_alu      — ALU de 32 bits (add, sub, or, and, slt)
        └── sc_dmem     — Memória de dados (256 × 32 bits, data.mif)
```

### Diagrama de temporização

As memórias (`sc_imem`, `sc_dmem`) usam `altsyncram` com `clock0 = ~clk` e saída não-registrada (`UNREGISTERED`). Isso garante que o endereço seja capturado na **borda de descida** e a saída esteja disponível combinatoriamente antes da próxima **borda de subida**:

```
posedge  ──┐          ┌── posedge
           │ negedge  │
           └────┬─────┘
                │
           imem/dmem capturam
           endereço → dado disponível
           combinatoriamente
                │
           decode → regfile → ALU → mux → setup
                                              │
                                         próximo posedge
                                         (PC e regfile atualizam)
```

Todo o caminho combinacional dispõe do período completo de **20 ns**.

---

## Sinais de controle

| Sinal    | R-type | `lw` | `sw` | `beq` |
|----------|:------:|:----:|:----:|:-----:|
| ALUSrc   | 0      | 1    | 1    | 0     |
| MemtoReg | 0      | 1    | —    | —     |
| RegWrite | 1      | 1    | 0    | 0     |
| MemRead  | 0      | 1    | 0    | 0     |
| MemWrite | 0      | 0    | 1    | 0     |
| Branch   | 0      | 0    | 0    | 1     |
| ALUOp    | `10`   | `00` | `00` | `01`  |

---

## Arquivos

| Arquivo            | Descrição |
|--------------------|-----------|
| `sc_top.sv`        | Módulo top-level |
| `sc_cpu.sv`        | CPU: conecta controle e datapath |
| `sc_control.sv`    | **Unidade de controle** (exercício para os alunos) |
| `sc_datapath.sv`   | Datapath completo |
| `sc_imem.sv`       | Memória de instruções (ROM, `altsyncram`) |
| `sc_dmem.sv`       | Memória de dados (RAM, `altsyncram`) |
| `sc_regfile.sv`    | Banco de registradores |
| `sc_alu.sv`        | ALU de 32 bits |
| `sc_alu_ctrl.sv`   | Controle da ALU |
| `sc_sign_ext.sv`   | Extensor de sinal |
| `sc_cpu_tb.sv`     | Testbench com geração e verificação de golden file |
| `program.mif`      | Programa de teste — formato Altera (referência / Quartus) |
| `program.hex`      | Programa de teste — formato `$readmemh` (simulação / síntese) |
| `data.mif`         | Memória de dados inicial — formato Altera (referência / Quartus) |
| `data.hex`         | Memória de dados inicial — formato `$readmemh` (simulação / síntese) |
| `sc_top.sdc`       | Restrições de timing (TimeQuest, 50 MHz) |
| `quartus/`         | Projeto Quartus Prime (`.qpf`, `.qsf`) |
| `modelsim/`        | Ambiente de simulação ModelSim |

---

## Programa de teste (`program.mif`)

O programa cobre todas as instruções suportadas e produz resultados determinísticos verificáveis:

```asm
lw  x1,  0(x0)      # x1 = 5  (A)
lw  x2,  4(x0)      # x2 = 3  (B)
add x3,  x1, x2     # x3 = 8
sub x4,  x1, x2     # x4 = 2
and x5,  x1, x2     # x5 = 1
or  x6,  x1, x2     # x6 = 7
slt x7,  x2, x1     # x7 = 1  (3 < 5, true)
slt x8,  x1, x2     # x8 = 0  (5 < 3, false)
sw  x3,  8(x0)      # mem[8]  = 8
sw  x4, 12(x0)      # mem[12] = 2
sw  x5, 16(x0)      # mem[16] = 1
sw  x6, 20(x0)      # mem[20] = 7
sw  x7, 24(x0)      # mem[24] = 1
sw  x8, 28(x0)      # mem[28] = 0
beq x1,  x2, +8     # NÃO tomado (x1 ≠ x2)
lw  x9,  8(x0)      # x9 = 8  (verifica roundtrip sw/lw)
beq x3,  x9, +8     # TOMADO (x3 = x9 = 8), pula próxima instrução
add x10, x3, x3     # PULADO — x10 = 0; se executado erroneamente, x10 = 16
beq x0,  x0, 0      # halt
```

---

## Simulação (ModelSim)

### 1. Compilar os arquivos

No terminal do ModelSim (diretório `modelsim/`):

```tcl
vlib work
vmap work work
vlog -sv ../sc_alu.sv ../sc_alu_ctrl.sv ../sc_control.sv \
         ../sc_sign_ext.sv ../sc_regfile.sv               \
         ../sc_imem.sv ../sc_dmem.sv                      \
         ../sc_datapath.sv ../sc_cpu.sv ../sc_cpu_tb.sv
```

> Os arquivos `program.hex` e `data.hex` devem estar no diretório de trabalho da simulação. Copie-os para `modelsim/` ou ajuste o caminho no `.mpf`.
> A biblioteca `altera_mf` não é mais necessária — `sc_imem` e `sc_dmem` são arrays SV puros.

### 2. Verificar a implementação (aluno)

O arquivo `golden.txt` deve estar presente no diretório de trabalho da simulação (fornecido pelo professor).

```tcl
vsim work.sc_cpu_tb
run -all
```

Durante a simulação, cada escrita em registrador ou memória é impressa no console:

```
[cycle   2] REG  x1  <= 00000005
[cycle   3] REG  x2  <= 00000003
[cycle   4] REG  x3  <= 00000008
...
[cycle   9] MEM  [word 02] <= 00000008
[cycle  10] MEM  [word 03] <= 00000002
```

Ao final, gera `output.txt` e compara linha a linha com `golden.txt`:

```
=== PASS: all 42 lines match ===
```
ou
```
=== FAIL: 3 mismatch(es) in 42 lines ===
  line  15 MISMATCH
    expected: CYCLE  15  PC=0000003c
    got:      CYCLE  15  PC=00000040
```

### Conteúdo do golden file

```
CYCLE   1  PC=00000000
CYCLE   2  PC=00000004
...
CYCLE  18  PC=00000048
---
x0  = 00000000
x1  = 00000005
x2  = 00000003
x3  = 00000008
x4  = 00000002
x5  = 00000001
x6  = 00000007
x7  = 00000001
x8  = 00000000
x9  = 00000008
x10 = 00000000
---
MEM[00] = 00000005
MEM[01] = 00000003
MEM[02] = 00000008
MEM[03] = 00000002
MEM[04] = 00000001
MEM[05] = 00000007
MEM[06] = 00000001
MEM[07] = 00000000
```

---

## Síntese (Quartus Prime)

1. Abra `quartus/riscv_single_cycle.qpf` no Quartus Prime 21.1.1 Lite.
2. Execute **Processing → Start Compilation** (`Ctrl+L`).
3. Grave o bitstream na placa: **Tools → Programmer**.

### Pinos mapeados (DE2-115)

| Sinal  | Pino | Descrição                  |
|--------|------|----------------------------|
| `clk`  | Y2   | CLOCK_50 (50 MHz)          |
| `rst_n`| M23  | KEY[0] (reset ativo-baixo) |

### Restrições de timing (`sc_top.sdc`)

- Clock principal: 50 MHz (período de 20 ns)
- `rst_n`: `set_false_path` (reset assíncrono mecânico)
- `PC[*]`: `set_false_path` (saída para SignalTap/depuração)

---

## Exercício: implementar `sc_control.sv`

O arquivo `sc_control.sv` contém a unidade de controle principal. A interface é:

```systemverilog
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
```

Implemente o `case` sobre `Opcode` para os quatro tipos de instrução conforme a tabela de sinais de controle acima. Após implementar, use o testbench em modo de verificação para validar.

---

## Referências

- Patterson, D. A.; Hennessy, J. L. *Computer Organization and Design: RISC-V Edition*. 2ª ed. Morgan Kaufmann, 2020. Capítulos 4.1–4.4.
- [RISC-V Instruction Set Manual, Volume I: Unprivileged ISA](https://riscv.org/specifications/)
- Intel Quartus Prime Lite Edition 21.1.1
