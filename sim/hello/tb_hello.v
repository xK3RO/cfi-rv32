`timescale 1ns/1ps
module tb_hello;
    reg clk = 0;
    reg resetn = 1;
    always #5 clk = ~clk;
    integer cycles = 0;
    always @(posedge clk) if (resetn) cycles <= cycles + 1;
    wire mem_valid, mem_instr, trap;
    reg  mem_ready = 0;
    wire [31:0] mem_addr, mem_wdata;
    wire [3:0]  mem_wstrb;
    reg  [31:0] mem_rdata = 0;
    picorv32 cpu (
        .clk(clk), .resetn(resetn), .trap(trap),
        .mem_valid(mem_valid), .mem_instr(mem_instr), .mem_ready(mem_ready),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb), .mem_rdata(mem_rdata),
        .pcpi_wr(1'b0), .pcpi_rd(32'b0), .pcpi_wait(1'b0), .pcpi_ready(1'b0), .irq(32'b0)
    );
    reg [31:0] memory [0:1023];
    initial $readmemh("build/hello.hex", memory);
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
                $display("PASS: firmware finished after %0d cycles", cycles); $finish;
            end else begin
                $display("ERROR: access to unmapped address %08x", mem_addr); $finish;
            end
        end
    end
    initial begin #1 resetn = 0; repeat (10) @(posedge clk); resetn = 1; end
    always @(posedge clk) if (resetn && trap) begin $display("FAIL: CPU trapped after %0d cycles", cycles); $finish; end
    initial begin #1_000_000; $display("FAIL: timeout"); $finish; end
endmodule
