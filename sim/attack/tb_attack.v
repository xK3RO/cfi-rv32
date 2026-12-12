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
    reg [31:0] memory [0:1023];
    initial $readmemh("build/attack.hex", memory);
    always @(posedge clk) begin
        mem_ready <= 0;
        if (mem_valid && !mem_ready) begin
            mem_ready <= 1;
            if (mem_addr < 32'h0000_1000) begin
                mem_rdata <= memory[mem_addr[11:2]];
                if (mem_wstrb[0]) memory[mem_addr[11:2]][ 7: 0] <= mem_wdata[ 7: 0];
                if (mem_wstrb[1]) memory[mem_addr[11:2]][15: 8] <= mem_wdata[15: 8];
                if (mem_wstrb[2]) memory[mem_addr[11:2]][23:16] <= mem_wdata[23:16];
                if (mem_wstrb[3]) memory[mem_addr[11:2]][31:24] <= mem_wdata[31:24];
            end else if (mem_addr == 32'h1000_0000 && mem_wstrb != 0) begin
                $write("%c", mem_wdata[7:0]); $fflush;
            end else if (mem_addr == 32'h2000_0000 && mem_wstrb != 0) begin
                $display("\nDONE: CFI=%0d, faults=%0d, cycles=%0d", cfi_en, faults, cycles); $finish;
            end else begin
                $display("ERROR: unmapped address %08x", mem_addr); $finish;
            end
        end
    end
    initial begin #1 resetn = 0; repeat (10) @(posedge clk); resetn = 1; end
    always @(posedge clk) if (resetn && trap) begin $display("FAIL: trap at %0d", cycles); $finish; end
    initial begin #1_000_000; $display("FAIL: timeout"); $finish; end
endmodule
