// EVN top: PicoRV32 + shadow stack running firmware/attack from on-chip RAM.
// LED: red = CFI fault seen, green = finished clean, blue = trap/bad access.
// CFI on/off comes from cfi_en_in (Husky PDIC), sampled during reset: one bitstream.
module evn_cfi_top (input clk, input rst_n_in, input cfi_en_in,
                    output led_r, output led_g, output led_b, output reg trig = 0,
                    output fault_out, output evil_out, output done_out);
    // clk comes from the Husky (HS2) on pin 37, so the Husky can glitch it.
    // STANDALONE build (no wires): use the EVN's own 12 MHz oscillator instead,
    // and fix CFI on/off at build time (CFI_OFF), since pin 38 is not wired.
    wire cclk;
`ifdef STANDALONE
    SB_HFOSC #(.CLKHF_DIV("0b10")) osc (.CLKHFEN(1'b1), .CLKHFPU(1'b1), .CLKHF(cclk)); // 48/4 = 12 MHz
  `ifdef CFI_OFF
    wire cfi_pin = 1'b0;
  `else
    wire cfi_pin = 1'b1;
  `endif
`else
    assign cclk = clk;
    wire cfi_pin = cfi_en_in;
`endif

    // rst_n_in comes from the Husky, not from our clock, so pass it through
    // two flip-flops first (avoids metastability).
    reg [1:0] rst_sync = 0;
    always @(posedge cclk) rst_sync <= {rst_sync[0], rst_n_in};

    // hold reset ~5 ms after the Husky releases nRST
    reg [15:0] rst_cnt = 0;
    wire resetn = &rst_cnt;
    always @(posedge cclk)
        if (!rst_sync[1])  rst_cnt <= 0;
        else if (!resetn)  rst_cnt <= rst_cnt + 1;

    // CFI on/off from the Husky's PDIC pin, synchronized. The core reads it
    // only while in reset and stores it as an 8-bit code
    // (rtl/cfi_enable_code.v), so it cannot change in the middle of a run.
    // Starting value 01: in the osc builds cfi_pin is a constant, and a start
    // value equal to it would let synthesis remove the switch (and, for off,
    // all of the CFI logic). Reset is much longer than the 2 cycles it lasts.
    reg [1:0] cfi_sync = 2'b01;
    always @(posedge cclk) cfi_sync <= {cfi_sync[0], cfi_pin};
    wire cfi_enable = cfi_sync[1];

    wire mem_valid, mem_instr, trap, cfi_fault, cfi_locked;
    reg  mem_ready = 0;
    wire [31:0] mem_addr, mem_wdata;
    wire [3:0]  mem_wstrb;
    reg  [31:0] mem_rdata = 0;

    // STOCK build: the unmodified PicoRV32, with everything else in this file
    // unchanged (same RAM, pins, clock, reset and trigger), for a fair
    // area and Fmax comparison. It has no CFI, so cfi_fault is always 0.
`ifdef STOCK
    assign cfi_fault = 1'b0;
    assign cfi_locked = 1'b0;
    picorv32 cpu (
        .clk(cclk), .resetn(resetn), .trap(trap),
`else
    picorv32_cfi cpu (
        .clk(cclk), .resetn(resetn), .trap(trap),
        .cfi_enable(cfi_enable), .cfi_fault(cfi_fault), .cfi_locked(cfi_locked),
`endif
        .mem_valid(mem_valid), .mem_instr(mem_instr), .mem_ready(mem_ready),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb), .mem_rdata(mem_rdata),
        .pcpi_wr(1'b0), .pcpi_rd(32'b0), .pcpi_wait(1'b0), .pcpi_ready(1'b0), .irq(32'b0)
    );

    // the fault is a 1-cycle pulse, so latch it for the LED. cfi_locked is
    // included so a corrupted enable code also shows as detected (red).
    reg fault_seen = 0;
    always @(posedge cclk)
        if (!resetn)                      fault_seen <= 0;
        else if (cfi_fault | cfi_locked) fault_seen <= 1;

    // 4 KB RAM, same memory map as the testbench
    reg [31:0] memory [0:1023];
    // which program goes in RAM: FPTR = function-pointer (landing pad) attack
`ifdef FPTR
    initial $readmemh("../../sim/attack/build/fptr.hex", memory);
`else
    initial $readmemh("../../sim/attack/build/attack.hex", memory);
`endif
    reg done = 0, err = 0, evil = 0;
    always @(posedge cclk) begin
        mem_ready <= 0;
        if (resetn && trap) err <= 1;
        if (cfi_fault) trig <= 0;          // fault: drop the Husky trigger
        if (mem_valid && !mem_ready && !done && !err) begin
            if (mem_addr < 32'h0000_1000) begin
                mem_ready <= 1;
                mem_rdata <= memory[mem_addr[11:2]];
                if (mem_wstrb[0]) memory[mem_addr[11:2]][ 7: 0] <= mem_wdata[ 7: 0];
                if (mem_wstrb[1]) memory[mem_addr[11:2]][15: 8] <= mem_wdata[15: 8];
                if (mem_wstrb[2]) memory[mem_addr[11:2]][23:16] <= mem_wdata[23:16];
                if (mem_wstrb[3]) memory[mem_addr[11:2]][31:24] <= mem_wdata[31:24];
            end else if (mem_addr == 32'h1000_0000) begin
                mem_ready <= 1;          // UART write
                if (mem_wstrb[0] && mem_wdata[7:0] == 8'h58) evil <= 1;  // 'X' = evil ran
            end else if (mem_addr == 32'h3000_0000) begin
                mem_ready <= 1;          // Husky trigger pin: bit 0 = level
                if (mem_wstrb[0]) trig <= mem_wdata[0];
            end else if (mem_addr == 32'h2000_0000) begin
                done <= 1;               // finished: stop answering, so the CPU freezes here
            end else begin
                err <= 1;
            end
        end
        if (!resetn) begin           // last assignment wins: reset clears everything
            done <= 0; err <= 0; evil <= 0; trig <= 0;
        end
    end

    SB_RGBA_DRV #(.CURRENT_MODE("0b1"), .RGB0_CURRENT("0b000001"),
                  .RGB1_CURRENT("0b000001"), .RGB2_CURRENT("0b000001")) rgb (
        .CURREN(1'b1), .RGBLEDEN(1'b1),
        .RGB0PWM(err),                        // blue
        .RGB1PWM(done),// green
        .RGB2PWM(fault_seen),                 // red
        .RGB0(led_b), .RGB1(led_g), .RGB2(led_r));

    assign fault_out = fault_seen;
    assign evil_out  = evil;
    assign done_out  = done;
endmodule
