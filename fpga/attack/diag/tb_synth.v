`timescale 1ns/1ps
module tb_synth;
    reg c = 0;
    always #41.667 c = ~c;           // 12 MHz, replaces the internal oscillator
    wire r, g, b;
    evn_cfi_top dut (.led_r(r), .led_g(g), .led_b(b));
    initial force dut.clk = c;
    always @(dut.fault_seen or dut.done or dut.err) $display("t=%0t ns  fault=%b done=%b err=%b", $time, dut.fault_seen, dut.done, dut.err);
    initial begin #8_000_000; $display("END fault=%b done=%b err=%b", dut.fault_seen, dut.done, dut.err); $finish; end
endmodule
