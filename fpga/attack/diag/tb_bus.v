`timescale 1ns/1ps
module tb_bus;
    reg c = 0;
    always #41.667 c = ~c;
    wire r, g, b;
    evn_cfi_top dut (.led_r(r), .led_g(g), .led_b(b));
    initial force dut.clk = c;
    integer n = 0;
    always @(posedge c) begin
        if (dut.fault_seen && n < 25) begin
            n = n + 1;
            $display("valid=%b ready=%b instr=%b addr=%08x wstrb=%b rdata=%08x trap=%b err=%b",
                dut.cpu.mem_valid, dut.cpu.mem_ready, dut.cpu.mem_instr, dut.cpu.mem_addr, dut.cpu.mem_wstrb, dut.cpu.mem_rdata, dut.cpu.trap, dut.err);
        end
    end
    initial begin #6_000_000; $finish; end
endmodule
