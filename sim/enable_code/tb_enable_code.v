`timescale 1ns/1ps
// Tests rtl/cfi_enable_code.v: loading in reset, holding after reset, a reset
// that is too short, and all 256 possible stored values (only the exact OFF code may turn CFI off).
module tb_enable_code;
    reg clk = 0, resetn = 0, enable_in = 1;
    always #5 clk = ~clk;
    wire cfi_on, bad;
    cfi_enable_code dut (.clk(clk), .resetn(resetn), .enable_in(enable_in),
                         .cfi_on(cfi_on), .bad(bad));

    integer i, errors = 0, n_off = 0, n_bad = 0;

    task check(input exp_on, input exp_bad);
        if (cfi_on !== exp_on || bad !== exp_bad) begin
            errors = errors + 1;
            $display("FAIL: code=%b cfi_on=%b bad=%b (expected %b %b)",
                     dut.code, cfi_on, bad, exp_on, exp_bad);
        end
    endtask

    initial begin
        // load ON in reset (8 cycles), then change the input after reset: must not matter
        repeat (8) @(negedge clk);
        resetn = 1; enable_in = 0;
        repeat (3) @(negedge clk);
        check(1, 0);
        // load OFF in reset, same test the other way
        resetn = 0;
        repeat (8) @(negedge clk);
        resetn = 1; enable_in = 1;
        repeat (3) @(negedge clk);
        check(0, 0);
        // reset too short (1 to 7 cycles): half-loaded code must fail safe
        for (i = 1; i < 8; i = i + 1) begin
            dut.code = 8'hA5; enable_in = 0; resetn = 0;
            repeat (i) @(negedge clk);
            resetn = 1;
            @(negedge clk);
            check(1, 1);
        end
        // put every possible value in the flip-flops
        for (i = 0; i < 256; i = i + 1) begin
            dut.code = i[7:0];
            #1;
            check(i[7:0] != 8'h5A, i[7:0] != 8'h5A && i[7:0] != 8'hA5);
            if (!cfi_on) n_off = n_off + 1;
            if (bad)     n_bad = n_bad + 1;
        end
        $display("256 codes: %0d turn CFI off, %0d flagged as corrupted", n_off, n_bad);
        if (errors == 0 && n_off == 1 && n_bad == 254) $display("PASS");
        else $display("FAIL: %0d errors", errors);
        $finish;
    end
endmodule
