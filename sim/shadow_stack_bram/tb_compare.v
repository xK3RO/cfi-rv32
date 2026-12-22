`timescale 1ns/1ps
// Drives the flip-flop and block RAM shadow stacks with the same random
// pushes, pops and resets, and checks that every output matches every cycle.
module tb_compare;
    reg clk = 0, resetn = 0, push_valid = 0, pop_valid = 0, cfi_enable = 1;
    reg [31:0] push_addr = 0, pop_addr = 0;
    always #5 clk = ~clk;

    wire f_a, f_b; wire [1:0] c_a, c_b; wire [4:0] n_a, n_b;
    cfi_shadow_stack ff (.clk(clk), .resetn(resetn), .push_valid(push_valid), .push_addr(push_addr),
        .pop_valid(pop_valid), .pop_addr(pop_addr), .cfi_enable(cfi_enable),
        .fault(f_a), .fault_cause(c_a), .count(n_a));
    cfi_shadow_stack_bram br (.clk(clk), .resetn(resetn), .push_valid(push_valid), .push_addr(push_addr),
        .pop_valid(pop_valid), .pop_addr(pop_addr), .cfi_enable(cfi_enable),
        .fault(f_b), .fault_cause(c_b), .count(n_b));

    // Copy of the stack, so most pops use the right address
    reg [31:0] model [0:15];
    integer i, r, bias, errors = 0, pushes = 0, good = 0, bad = 0, under = 0, over = 0, pushpop = 0;
    reg prev_push = 0;

    initial begin
        repeat (3) @(negedge clk);
        for (i = 0; i < 200000; i = i + 1) begin
            // long phases that lean toward pushing or popping, to reach full and empty
            bias       = ((i / 64) % 2) ? 65 : 35;
            r          = $urandom % 100;
            resetn     = ($urandom % 1000) != 0;
            cfi_enable = ($urandom % 20) != 0;
            push_valid = r < bias;
            pop_valid  = r >= bias - 5 && r < 95;   // both at once 5% of the time
            push_addr  = $urandom;
            pop_addr   = (n_a != 0) ? model[n_a - 1] : $urandom;
            if ($urandom % 10 == 0) pop_addr = pop_addr ^ (32'd1 << ($urandom % 32));
            if (resetn && push_valid && !pop_valid && n_a < 16) model[n_a] = push_addr;
            if (resetn && pop_valid && prev_push) pushpop = pushpop + 1;
            prev_push = resetn && push_valid && !pop_valid && n_a < 16;
            if (prev_push) pushes = pushes + 1;
            r = resetn && pop_valid && n_a != 0;
            @(negedge clk);
            if (f_a !== f_b || c_a !== c_b || n_a !== n_b) begin
                errors = errors + 1;
                if (errors <= 5) $display("DIFFERENT at step %0d: fault %b/%b cause %0d/%0d count %0d/%0d", i, f_a, f_b, c_a, c_b, n_a, n_b);
            end
            if (r && c_a == 0) good = good + 1;
            if (c_a == 1) bad = bad + 1;
            if (c_a == 2) under = under + 1;
            if (c_a == 3) over = over + 1;
        end
        $display("pushes %0d, good pops %0d, mismatches %0d, underflows %0d, overflows %0d, pop right after push %0d",
                 pushes, good, bad, under, over, pushpop);
        if (errors == 0) $display("PASS: identical in all 200000 cycles");
        else $display("FAIL: %0d cycles differ", errors);
        $finish;
    end
endmodule
