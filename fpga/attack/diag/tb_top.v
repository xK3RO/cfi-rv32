`timescale 1ns/1ps
module tb_top;
    wire r, g, b;
    evn_cfi_top dut (.led_r(r), .led_g(g), .led_b(b));
    integer cyc = 0;
    always @(posedge dut.clk) cyc <= cyc + 1;
    always @(posedge dut.clk) if (dut.cfi_fault)
        $display("cycle %0d: CFI FAULT (pc=%08x)", cyc, dut.cpu.reg_pc);
    always @(posedge dut.clk) if (dut.mem_valid && dut.mem_ready == 0 && dut.mem_wstrb != 0)
        $display("cycle %0d: store addr=%08x data=%08x", cyc, dut.mem_addr, dut.mem_wdata);
    always @(posedge dut.err)
        $display("cycle %0d: ERROR  addr=%08x wstrb=%b instr=%b trap=%b pc=%08x", cyc, dut.mem_addr, dut.mem_wstrb, dut.mem_instr, dut.trap, dut.cpu.reg_pc);
    always @(dut.trig) $display("t=%0t ns: TRIG=%b", $time, dut.trig);
    always @(posedge dut.done)
        $display("cycle %0d: DONE", cyc);
    initial begin
        #8_000_000;
        $display("END: fault_seen=%b done=%b err=%b", dut.fault_seen, dut.done, dut.err);
        $finish;
    end
endmodule
