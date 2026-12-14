// EVN top: PicoRV32 + shadow stack running firmware/attack from on-chip RAM.
// LED: red = CFI fault seen, green = finished clean, blue = trap/bad access.
// CFI on/off comes from cfi_en_in (Husky PDIC), sampled during reset: one bitstream.
module evn_cfi_top (input clk, input rst_n_in, input cfi_en_in,
                    output led_r, output led_g, output led_b, output reg trig = 0,
                    output fault_out, output evil_out, output done_out);
    // clk now comes from the Husky (HS2) on pin 37, so the Husky can glitch it.

    // rst_n_in comes from the Husky, not from our clock, so pass it through
    // two flip-flops first (avoids metastability).
    reg [1:0] rst_sync = 0;
    always @(posedge clk) rst_sync <= {rst_sync[0], rst_n_in};

    // hold reset ~5 ms after the Husky releases nRST
    reg [15:0] rst_cnt = 0;
    wire resetn = &rst_cnt;
    always @(posedge clk)
        if (!rst_sync[1])  rst_cnt <= 0;
        else if (!resetn)  rst_cnt <= rst_cnt + 1;

    // CFI on/off from the Husky's PDIC pin. Synchronized, and only sampled
    // while in reset, so it cannot change in the middle of a run.
    reg [1:0] cfi_sync = 0;
    reg cfi_enable = 1;
    always @(posedge clk) begin
        cfi_sync <= {cfi_sync[0], cfi_en_in};
        if (!resetn) cfi_enable <= cfi_sync[1];
    end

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

    // the fault is a 1-cycle pulse, so latch it for the LED
    reg fault_seen = 0;
    always @(posedge clk)
        if (!resetn)        fault_seen <= 0;
        else if (cfi_fault) fault_seen <= 1;

    // 4 KB RAM, same memory map as the testbench
    reg [31:0] memory [0:1023];
    initial $readmemh("../../sim/attack/build/attack.hex", memory);
    reg done = 0, err = 0, evil = 0;
    always @(posedge clk) begin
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
