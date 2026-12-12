// EVN top: PicoRV32 + shadow stack running firmware/attack from on-chip RAM.
// LED: red = CFI fault seen, green = finished clean, blue = trap/bad access.
// Build with -DCFI_OFF for the "CFI disabled" bitstream.
module evn_cfi_top (output led_r, output led_g, output led_b, output reg trig = 0);
    wire clk;
    SB_HFOSC #(.CLKHF_DIV("0b10")) osc (.CLKHFEN(1'b1), .CLKHFPU(1'b1), .CLKHF(clk)); // 12 MHz

    // hold reset ~5 ms after power-up
    reg [15:0] rst_cnt = 0;   // ~5 ms: let the internal oscillator settle
    wire resetn = &rst_cnt;
    always @(posedge clk) if (!resetn) rst_cnt <= rst_cnt + 1;

`ifdef CFI_OFF
    wire cfi_enable = 1'b0;
`else
    wire cfi_enable = 1'b1;
`endif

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
    always @(posedge clk) if (cfi_fault) fault_seen <= 1;

    // 4 KB RAM, same memory map as the testbench
    reg [31:0] memory [0:1023];
    initial $readmemh("../../sim/attack/build/attack.hex", memory);
    reg done = 0, err = 0;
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
                mem_ready <= 1;          // UART write: ignored on the board
            end else if (mem_addr == 32'h3000_0000) begin
                mem_ready <= 1;          // Husky trigger pin: bit 0 = level
                if (mem_wstrb[0]) trig <= mem_wdata[0];
            end else if (mem_addr == 32'h2000_0000) begin
                done <= 1;               // finished: stop answering, so the CPU freezes here
            end else begin
                err <= 1;
            end
        end
    end

    SB_RGBA_DRV #(.CURRENT_MODE("0b1"), .RGB0_CURRENT("0b000001"),
                  .RGB1_CURRENT("0b000001"), .RGB2_CURRENT("0b000001")) rgb (
        .CURREN(1'b1), .RGBLEDEN(1'b1),
        .RGB0PWM(err),                        // blue
        .RGB1PWM(done),// green
        .RGB2PWM(fault_seen),                 // red
        .RGB0(led_b), .RGB1(led_g), .RGB2(led_r));
endmodule
