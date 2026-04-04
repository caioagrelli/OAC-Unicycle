// =============================================================================
// sc_cpu_tb.sv
// Testbench for sc_cpu — golden-file generation and verification
//
// -- Modes --------------------------------------------------------------------
//   GOLDEN_MODE = 1  (professor)
//     Simulates the reference implementation and writes golden.txt.
//     Distribute golden.txt to students alongside an empty sc_control.sv.
//
//   GOLDEN_MODE = 0  (student, default)
//     Simulates the student's sc_control.sv, writes output.txt, then
//     compares it line-by-line against golden.txt and prints PASS / FAIL.
//
// -- What is recorded (golden.txt / output.txt) --------------------------------
//   One line per clock cycle after reset:
//     CYCLE   N  PC=xxxxxxxx
//   Separator on halt (PC unchanged):
//     ---
//   Registers x0..x10 at halt:
//     xN  = xxxxxxxx
//   ---
//   Data-memory words 00..07 at halt (written by SW instructions):
//     MEM[ww] = xxxxxxxx
//
// -- Expected results for program.mif -----------------------------------------
//   x0  = 00000000  (hardwired zero)
//   x1  = 00000005  (A = 5,   loaded by lw)
//   x2  = 00000003  (B = 3,   loaded by lw)
//   x3  = 00000008  (A+B = 8, add)
//   x4  = 00000002  (A-B = 2, sub)
//   x5  = 00000001  (A AND B, and)
//   x6  = 00000007  (A OR  B, or)
//   x7  = 00000001  (3 < 5,   slt  true)
//   x8  = 00000000  (5 < 3,   slt  false)
//   x9  = 00000008  (lw roundtrip: reloaded from mem[8] = x3)
//   x10 = 00000000  (SKIPPED by taken beq — must stay 0)
//   MEM[00] = 00000005  (initial A, not overwritten)
//   MEM[01] = 00000003  (initial B, not overwritten)
//   MEM[02] = 00000008  (sw x3)
//   MEM[03] = 00000002  (sw x4)
//   MEM[04] = 00000001  (sw x5)
//   MEM[05] = 00000007  (sw x6)
//   MEM[06] = 00000001  (sw x7)
//   MEM[07] = 00000000  (sw x8)
//
// -- How to run (ModelSim) ----------------------------------------------------
//   Professor (generate golden):
//     vsim -L altera_mf_ver -Gbv_GOLDEN_MODE=1 work.sc_cpu_tb
//     run -all
//
//   Student (verify):
//     vsim -L altera_mf_ver work.sc_cpu_tb
//     run -all
//
//   Compile all files first:
//     vlog sc_imem.sv sc_dmem.sv sc_regfile.sv sc_sign_ext.sv \
//          sc_alu.sv sc_alu_ctrl.sv sc_control.sv        \
//          sc_datapath.sv sc_cpu.sv sc_cpu_tb.sv
// =============================================================================

`timescale 1ns / 1ps

module sc_cpu_tb;

    // =========================================================================
    // Parameters
    // =========================================================================
    parameter int CLK_PERIOD   = 20;   // ns — 50 MHz
    parameter int RESET_CYCLES = 4;    // cycles rst_n held low
    parameter int MAX_CYCLES   = 60;   // timeout budget

    // Set to 1 to write golden.txt; leave 0 to verify against it.
    parameter bit GOLDEN_MODE  = 0;

    // =========================================================================
    // DUT
    // =========================================================================
    logic        clk;
    logic        rst_n;
    logic [31:0] PC;

    sc_cpu dut (
        .clk   (clk),
        .rst_n (rst_n),
        .PC    (PC)
    );

    // =========================================================================
    // Clock
    // =========================================================================
    initial clk = 0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    // =========================================================================
    // Data-memory write shadow
    //
    // Captures every SW write on the falling edge, which is the same edge
    // used by altsyncram (clock0 = ~clk) to register writes in sc_dmem.
    // This lets the golden file report the final data-memory contents without
    // needing to read back from the opaque altsyncram IP.
    // =========================================================================
    logic [31:0] mem_shadow [0:255];

    initial
        for (int i = 0; i < 256; i++) mem_shadow[i] = '0;

    always @(negedge clk)
        if (rst_n && dut.datapath.dmem.MemWrite)
            mem_shadow[dut.datapath.dmem.addr] <= dut.datapath.dmem.WriteData;

    // =========================================================================
    // Waveform dump
    // =========================================================================
    initial begin
        $dumpfile("sc_cpu_tb.vcd");
        $dumpvars(0, sc_cpu_tb);
    end

    // =========================================================================
    // Main sequence
    // =========================================================================
    integer      fd;
    logic [31:0] prev_pc;
    int          cycle;

    initial begin
        // --- Reset -----------------------------------------------------------
        rst_n = 0;
        repeat (RESET_CYCLES) @(posedge clk);
        @(negedge clk);         // release on negedge to avoid setup-time issues
        rst_n = 1;

        // --- Open output file ------------------------------------------------
        fd = $fopen(GOLDEN_MODE ? "golden.txt" : "output.txt", "w");
        if (fd == 0) begin
            $display("ERROR: could not open output file.");
            $finish;
        end

        // --- Run until halt (PC stable for two consecutive cycles) -----------
        prev_pc = ~32'h0;   // sentinel value — never equals a real PC
        cycle   = 0;

        while (1) begin
            @(posedge clk);
            cycle++;

            $fdisplay(fd, "CYCLE %3d  PC=%08h", cycle, PC);

            if (PC === prev_pc) begin
                dump_state();
                break;
            end

            prev_pc = PC;

            if (cycle >= MAX_CYCLES) begin
                $display("TIMEOUT: halt not reached after %0d cycles.", MAX_CYCLES);
                $fclose(fd);
                $finish;
            end
        end

        $fclose(fd);

        // --- Generate or verify ----------------------------------------------
        if (GOLDEN_MODE)
            $display("Golden file written -> golden.txt");
        else
            verify_output();

        $finish;
    end

    // =========================================================================
    // dump_state
    // Appends register x0..x10 and data-memory words 00..07 to fd.
    // Uses hierarchical references valid in simulation (not synthesised).
    // =========================================================================
    task automatic dump_state;
        logic [31:0] v;

        $fdisplay(fd, "---");
        for (int i = 0; i <= 10; i++) begin
            // x0 is hardwired to zero; read the array for x1..x10
            v = (i == 0) ? 32'h0 : dut.datapath.regfile.regs[i];
            $fdisplay(fd, "x%-2d = %08h", i, v);
        end

        $fdisplay(fd, "---");
        for (int w = 0; w <= 7; w++)
            $fdisplay(fd, "MEM[%02d] = %08h", w, mem_shadow[w]);
    endtask

    // =========================================================================
    // verify_output
    // Compares output.txt line-by-line against golden.txt and reports
    // PASS or FAIL with details about every mismatch found.
    // =========================================================================
    task automatic verify_output;
        integer fg, fo;
        string  lg, lo;
        int     ng, no;
        int     lineno, errs;

        fg = $fopen("golden.txt", "r");
        if (fg == 0) begin
            $display("ERROR: golden.txt not found — run with GOLDEN_MODE=1 first.");
            return;
        end
        fo = $fopen("output.txt", "r");

        lineno = 0;
        errs   = 0;

        forever begin
            ng = $fgets(lg, fg);
            no = $fgets(lo, fo);

            if (ng == 0 && no == 0) break;   // both files ended cleanly

            lineno++;

            if (ng == 0) begin
                $display("  MISMATCH: golden.txt ended before output.txt (line %0d)", lineno);
                errs++;
                break;
            end
            if (no == 0) begin
                $display("  MISMATCH: output.txt ended before golden.txt (line %0d)", lineno);
                errs++;
                break;
            end

            if (lg != lo) begin
                errs++;
                // Strip the trailing newline for a cleaner display
                $display("  line %3d MISMATCH", lineno);
                $display("    expected: %s", lg.substr(0, lg.len() - 2));
                $display("    got:      %s", lo.substr(0, lo.len() - 2));
            end
        end

        $fclose(fg);
        $fclose(fo);

        $display("");
        if (errs == 0)
            $display("=== PASS: all %0d lines match ===", lineno);
        else
            $display("=== FAIL: %0d mismatch(es) in %0d lines ===", errs, lineno);
    endtask

endmodule
