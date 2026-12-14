`timescale 1ns/1ps
// Sim of the exact EVN top, driven the way the Husky will drive it:
// clock comes in from outside, reset is pulsed, CFI is switched by a pin.
// Three runs in a row: CFI on, CFI off, CFI on again (checks reset clears everything).
module tb_top;
    reg clk = 0, rst_n = 0, cfi_en = 1;
    always #41.667 clk = ~clk;        // 12 MHz, same as the Husky clkgen setting

    wire r, g, b, trig, fault_out, evil_out, done_out;
    evn_cfi_top dut (.clk(clk), .rst_n_in(rst_n), .cfi_en_in(cfi_en),
                     .led_r(r), .led_g(g), .led_b(b), .trig(trig),
                     .fault_out(fault_out), .evil_out(evil_out), .done_out(done_out));

    integer cyc = 0, fails = 0;
    always @(posedge clk) cyc <= cyc + 1;
    always @(posedge clk) if (dut.cfi_fault)
        $display("cycle %0d: CFI FAULT (pc=%08x)", cyc, dut.cpu.reg_pc);
    always @(posedge trig)    $display("cycle %0d: TRIG high", cyc);
    always @(negedge trig)    $display("cycle %0d: TRIG low", cyc);
    always @(posedge evil_out) $display("cycle %0d: EVIL code ran", cyc);
    always @(posedge done_out) $display("cycle %0d: DONE", cyc);

    // one attempt: hold reset, set the CFI switch, release, wait, check the 3 result pins
    task run(input cfi, input exp_fault, input exp_evil, input exp_done);
        begin
            rst_n = 0; cfi_en = cfi;
            #10_000;                  // 10 us in reset
            rst_n = 1;
            #6_000_000;               // ~5.5 ms reset counter, then the program
            if (fault_out === exp_fault && evil_out === exp_evil && done_out === exp_done)
                $display("CFI=%0d: fault=%b evil=%b done=%b err=%b  PASS",
                         cfi, fault_out, evil_out, done_out, dut.err);
            else begin
                $display("CFI=%0d: fault=%b evil=%b done=%b err=%b  FAIL (expected %b %b %b)",
                         cfi, fault_out, evil_out, done_out, dut.err, exp_fault, exp_evil, exp_done);
                fails = fails + 1;
            end
        end
    endtask

    initial begin
        run(1, 1, 0, 0);   // CFI on: fault caught, attacker code never runs, CPU traps
        run(0, 0, 1, 1);   // CFI off: attacker code runs, then finishes
        run(1, 1, 0, 0);   // CFI on again: proves reset cleared the old flags
        if (fails == 0) $display("ALL 3 RUNS PASS"); else $display("%0d RUN(S) FAILED", fails);
        $finish;
    end
endmodule
