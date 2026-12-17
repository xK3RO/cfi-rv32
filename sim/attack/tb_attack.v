`timescale 1ns/1ps
// Runs firmware/attack on picorv32_cfi. +CFI=1 (default) or +CFI=0.
module tb_attack;
    reg clk = 0, resetn = 1;
    always #5 clk = ~clk;
    integer cycles = 0, faults = 0, cfi_en = 1;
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
                if (cfi_en)    $display("FAIL: CFI on but the program finished (no trap)");
                else if (evil) $display("PASS (expected for CFI=0): attack reached evil");
                else           $display("FAIL: CFI off but evil never ran");
                $finish;
            end else begin
                $display("ERROR: unmapped address %08x", mem_addr); $finish;
            end
        end
    end
    initial begin #1 resetn = 0; repeat (10) @(posedge clk); resetn = 1; end
    // With CFI on, the core traps on the bad return. That is the expected result.
    always @(posedge clk) if (resetn && trap) begin
        if (cfi_en && faults > 0 && !evil)
            $display("\nPASS: CFI caught the attack (fault at cycle %0d, +%0d after trig; trap at cycle %0d)", fault_cycle, fault_cycle - trig_rise, cycles);
        else
            $display("\nFAIL: unexpected trap at cycle %0d (CFI=%0d, faults=%0d)", cycles, cfi_en, faults);
        $finish;
    end
    initial begin #1_000_000; $display("FAIL: timeout"); $finish; end
endmodule
