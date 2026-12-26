`timescale 1ns/1ps
// Runs firmware/attack on picorv32_cfi. +CFI=1 (default) or +CFI=0.
module tb_attack;
    reg clk = 0, resetn = 1;
    always #5 clk = ~clk;
    integer cycles = 0, faults = 0, cfi_en = 1;
    integer glitch = 0, glitched = 0;   // +GLITCH= option, see below
    reg cfi_enable;
    initial begin
        if (!$value$plusargs("CFI=%d", cfi_en)) cfi_en = 1;
        cfi_enable = cfi_en;
    end
    always @(posedge clk) if (resetn) cycles <= cycles + 1;
    wire mem_valid, mem_instr, trap, cfi_fault;
    reg  mem_ready = 0;
    wire [31:0] mem_addr, mem_wdata;
    wire [3:0]  mem_wstrb;
    reg  [31:0] mem_rdata = 0;
    picorv32_cfi cpu (
        .clk(clk), .resetn(resetn), .trap(trap),
        .cfi_enable(cfi_enable), .cfi_fault(cfi_fault),
        .mem_valid(mem_valid), .mem_instr(mem_instr), .mem_ready(mem_ready),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb), .mem_rdata(mem_rdata),
        .pcpi_wr(1'b0), .pcpi_rd(32'b0), .pcpi_wait(1'b0), .pcpi_ready(1'b0), .irq(32'b0)
    );
    always @(posedge clk) if (cfi_fault) begin
        faults = faults + 1;
        $display("CFI FAULT at cycle %0d", cycles);
    end
    // Trigger pin (0x30000000) and timing marks for the Husky glitch window
    reg trig = 0, evil = 0;
    integer trig_rise = -1, trig_fall = -1, fault_cycle = -1;
    always @(posedge clk) if (cfi_fault && fault_cycle < 0) fault_cycle = cycles;
    reg [31:0] memory [0:1023];
    reg [8*64-1:0] hexfile;   // +HEX=build/other.hex picks another program
    initial begin
        if (!$value$plusargs("HEX=%s", hexfile)) hexfile = "build/attack.hex";
        $readmemh(hexfile, memory);
    end
    always @(posedge clk) begin
        mem_ready <= 0;
        if (mem_valid && !mem_ready) begin
            mem_ready <= 1;
            if (mem_instr && trig_rise >= 0)   // log each fetch after trig rises
                $display("  fetch pc=%08x at cycle %0d (+%0d after trig)", mem_addr, cycles, cycles - trig_rise);
            if (mem_addr < 32'h0000_1000) begin
                mem_rdata <= memory[mem_addr[11:2]];
                if (mem_wstrb[0]) memory[mem_addr[11:2]][ 7: 0] <= mem_wdata[ 7: 0];
                if (mem_wstrb[1]) memory[mem_addr[11:2]][15: 8] <= mem_wdata[15: 8];
                if (mem_wstrb[2]) memory[mem_addr[11:2]][23:16] <= mem_wdata[23:16];
                if (mem_wstrb[3]) memory[mem_addr[11:2]][31:24] <= mem_wdata[31:24];
            end else if (mem_addr == 32'h1000_0000 && mem_wstrb != 0) begin
                $write("%c", mem_wdata[7:0]); $fflush;
                if (mem_wdata[7:0] == "X") evil <= 1;
            end else if (mem_addr == 32'h3000_0000 && mem_wstrb != 0) begin
                trig <= mem_wdata[0];
                if (mem_wdata[0] && !trig) begin trig_rise = cycles; $display("\nTRIG high at cycle %0d", cycles); end
                if (!mem_wdata[0] && trig) begin trig_fall = cycles; $display("TRIG low at cycle %0d (+%0d after trig)", cycles, cycles - trig_rise); end
            end else if (mem_addr == 32'h2000_0000 && mem_wstrb != 0) begin
                $display("\nDONE: CFI=%0d, faults=%0d, cycles=%0d", cfi_en, faults, cycles);
                if (cfi_en && glitch == 2 && evil) $display("BYPASS (expected for GLITCH=2): without the lock, one missed trap let the attack through");
                else if (cfi_en && glitch == 6 && evil) $display("BYPASS (expected for GLITCH=6): both checks lost, attack got through");
                else if (cfi_en) $display("FAIL: CFI on but the program finished (no trap)");
                else if (evil) $display("PASS (expected for CFI=0): attack reached evil");
                else           $display("FAIL: CFI off but evil never ran");
                $finish;
            end else begin
                $display("ERROR: unmapped address %08x", mem_addr); $finish;
            end
        end
    end
    initial begin #1 resetn = 0; repeat (10) @(posedge clk); resetn = 1; end

    // Simulated glitch on the trap (+GLITCH=1 or 2, CFI=1 only):
    //   1 = the core misses the trap on the fault's own clock edge;
    //       the lock should send it to trap one cycle later.
    //   2 = same, and the lock is switched off (how the core behaved
    //       before the lock). Both attacks are still caught, by the second
    //       checks one cycle later.
    initial begin
        if (!$value$plusargs("GLITCH=%d", glitch)) glitch = 0;
        if (glitch == 2) force cpu.cfi_locked = 1'b0;
    end
    // Simulated glitch on the CFI enable (+GLITCH=3 or 4, CFI=1 only), at
    // the moment the trigger goes high (just before the attacked jump):
    //   3 = flip one bit of the stored 8-bit enable code (+BIT=0..7, default 0).
    //       The code is then neither ON nor OFF, so CFI stays on and the
    //       lock sends the core to trap right away (fail safe).
    //   4 = force the first decoded enable wire to 0. The second enable code
    //       disagrees, so the lock sends the core to trap right away.
    integer flip_bit = 0;
    initial if (!$value$plusargs("BIT=%d", flip_bit)) flip_bit = 0;
    always @(negedge clk) if (glitched == 0 && trig_rise >= 0 && (glitch == 3 || glitch == 4)) begin
        glitched = 2;
        if (glitch == 3) begin
            cpu.cfi_en.code[flip_bit] = ~cpu.cfi_en.code[flip_bit];
            $display("GLITCH: enable code bit %0d flipped at cycle %0d, code is now %b", flip_bit, cycles, cpu.cfi_en.code);
        end else begin
            force cpu.cfi_on = 1'b0;
            $display("GLITCH: decoded enable forced to 0 at cycle %0d", cycles);
        end
    end
    // Lost checks (+GLITCH=5 or 6, CFI=1 only), for the whole run:
    //   5 = the first checks' faults are lost. The second checks should catch
    //       both attacks one cycle later.
    //   6 = all faults are lost: both attacks are expected to get through.
    initial begin
        #1 if (glitch == 5 || glitch == 6) begin
            force cpu.cfi_ss_fault = 1'b0;
            force cpu.cfi_lp_fault = 1'b0;
        end
        if (glitch == 6) begin
            force cpu.cfi_ss2_fault = 1'b0;
            force cpu.cfi_lp2_fault = 1'b0;
        end
    end
    always @(negedge clk) begin
        if (glitched == 1) begin release cpu.cfi_trap_req; glitched = 2; end
        if ((glitch == 1 || glitch == 2) && glitched == 0 && cfi_fault) begin
            force cpu.cfi_trap_req = 1'b0;     // this edge misses the trap
            glitched = 1;
            $display("GLITCH: trap request blocked for the edge after cycle %0d", cycles);
        end
    end
    // With CFI on, the core traps on the bad return. That is the expected result.
    always @(posedge clk) if (resetn && trap) begin
        if (cfi_en && faults > 0 && !evil)
            $display("\nPASS: CFI caught the attack (fault at cycle %0d, +%0d after trig; trap at cycle %0d)", fault_cycle, fault_cycle - trig_rise, cycles);
        else if (cfi_en && glitch == 3 && !evil && cpu.cfi_on === 1'b1)
            $display("\nPASS (expected for GLITCH=3): corrupted enable code, CFI stayed on and the core trapped at cycle %0d (+%0d after trig), before the attack", cycles, cycles - trig_rise);
        else if (cfi_en && glitch == 4 && !evil && cpu.cfi_locked)
            $display("\nPASS (expected for GLITCH=4): the two enable codes disagree, the core trapped at cycle %0d (+%0d after trig), before the attack", cycles, cycles - trig_rise);
        else
            $display("\nFAIL: unexpected trap at cycle %0d (CFI=%0d, faults=%0d)", cycles, cfi_en, faults);
        $finish;
    end
    initial begin #1_000_000; $display("FAIL: timeout"); $finish; end
endmodule
