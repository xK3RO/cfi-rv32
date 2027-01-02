`timescale 1ns/1ps
// Runs the normal program (firmware/normal) on one core and checks:
//   1. the answer it returns matches the host computer's answer (+EXPECT=)
//   2. no CFI fault and no trap (a false alarm is a FAIL)
// and prints the cycle count from reset to the end of the program.
//
// Build with -DSTOCK for unmodified PicoRV32, without it for picorv32_cfi.
// Options: +HEX=<file> (default build/normal_lpad.hex), +EXPECT=<hex answer>,
//          +CFI=1 (default) or +CFI=0 (CFI cores only)
// Example (from sim/normal, after scripts/build_normal.sh):
//   iverilog -DSTOCK -o build/stock.vvp tb_normal.v ../../third_party/picorv32/picorv32.v
//   vvp -n build/stock.vvp +EXPECT=$(cat build/expected.txt)
module tb_normal;
    reg clk = 0, resetn = 1;
    always #5 clk = ~clk;
    integer cycles = 0, fetches = 0, lpads = 0, faults = 0, cfi_en = 1;
    reg [31:0] expected;
    reg cfi_enable;
    reg [8*64-1:0] hexfile;
    reg [31:0] memory [0:1023];
    initial begin
        if (!$value$plusargs("CFI=%d", cfi_en)) cfi_en = 1;
        cfi_enable = cfi_en;
        if (!$value$plusargs("EXPECT=%h", expected)) begin
            $display("FAIL: no +EXPECT= answer given"); $finish;
        end
        if (!$value$plusargs("HEX=%s", hexfile)) hexfile = "build/normal_lpad.hex";
        $readmemh(hexfile, memory);
    end
    // cycles counts from the clock edge where reset is released
    always @(posedge clk) if (resetn) cycles <= cycles + 1;

    wire mem_valid, mem_instr, trap;
    reg  mem_ready = 0;
    wire [31:0] mem_addr, mem_wdata;
    wire [3:0]  mem_wstrb;
    reg  [31:0] mem_rdata = 0;
`ifdef STOCK
    localparam CORE = "stock";
    wire cfi_fault = 1'b0;               // stock core has no CFI
    picorv32 cpu (
`else
    localparam CORE = "cfi";
    wire cfi_fault;
    picorv32_cfi cpu (
        .cfi_enable(cfi_enable), .cfi_fault(cfi_fault),
`endif
        .clk(clk), .resetn(resetn), .trap(trap),
        .mem_valid(mem_valid), .mem_instr(mem_instr), .mem_ready(mem_ready),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb), .mem_rdata(mem_rdata),
        .pcpi_wr(1'b0), .pcpi_rd(32'b0), .pcpi_wait(1'b0), .pcpi_ready(1'b0), .irq(32'b0)
    );

    // Deepest the shadow stack got (it has 16 entries; 17 nested calls = overflow fault)
    integer max_depth = 0;
`ifndef STOCK
    always @(posedge clk) if (cpu.cfi_ss.count > max_depth) max_depth = cpu.cfi_ss.count;
`endif

    always @(posedge clk) if (resetn && cfi_fault) begin
        faults = faults + 1;
        $display("CFI FAULT at cycle %0d (false alarm: this program has no attack)", cycles);
    end

    always @(posedge clk) begin
        mem_ready <= 0;
        if (mem_valid && !mem_ready) begin
            mem_ready <= 1;
            if (mem_instr) begin
                fetches = fetches + 1;
                // lpad = auipc x0, label: opcode 0010111 with rd = x0
                if (memory[mem_addr[11:2]][11:0] == 12'h017) lpads = lpads + 1;
            end
            if (mem_addr < 32'h0000_1000) begin
                mem_rdata <= memory[mem_addr[11:2]];
                if (mem_wstrb[0]) memory[mem_addr[11:2]][ 7: 0] <= mem_wdata[ 7: 0];
                if (mem_wstrb[1]) memory[mem_addr[11:2]][15: 8] <= mem_wdata[15: 8];
                if (mem_wstrb[2]) memory[mem_addr[11:2]][23:16] <= mem_wdata[23:16];
                if (mem_wstrb[3]) memory[mem_addr[11:2]][31:24] <= mem_wdata[31:24];
            end else if (mem_addr == 32'h2000_0000 && mem_wstrb != 0) begin
                // one line the run script reads: keep this format
                $display("RESULT core=%0s cfi=%0d answer=%08x expected=%08x cycles=%0d fetches=%0d lpads=%0d max_depth=%0d faults=%0d",
                         CORE, cfi_en, mem_wdata, expected, cycles, fetches, lpads, max_depth, faults);
                if (mem_wdata !== expected) $display("FAIL: wrong answer");
                else if (faults != 0)     $display("FAIL: CFI fault on a normal program");
                else                      $display("PASS: right answer, no CFI fault, %0d cycles", cycles);
                $finish;
            end else begin
                $display("FAIL: unmapped address %08x", mem_addr); $finish;
            end
        end
    end
    initial begin #1 resetn = 0; repeat (10) @(posedge clk); resetn = 1; end
    always @(posedge clk) if (resetn && trap) begin
        $display("FAIL: core trapped at cycle %0d (faults=%0d)", cycles, faults); $finish;
    end
    initial begin #50_000_000; $display("FAIL: timeout"); $finish; end
endmodule
