`timescale 1ns/1ps
// Random calls and returns (some corrupted, some too deep) go to both return
// checks. The second check must give the same answer as the first one, exactly
// one clock cycle later. A call when the stack is full is flagged by both in
// the same cycle, because the second check delays only returns.
module tb_return_check2;
    reg clk = 0, resetn = 0;
    always #5 clk = ~clk;

    reg         push = 0, jump = 0, is_ret = 0;
    reg  [31:0] push_addr = 0, target = 0, pc = 0;
    wire        fault1, fault2;
    wire [1:0]  cause1;             // 3 = stack full

    // first check: compares the target in the jump cycle
    cfi_shadow_stack_bram first (.clk(clk), .resetn(resetn), .push_valid(push), .push_addr(push_addr),
        .pop_valid(jump && is_ret), .pop_addr(target), .cfi_enable(1'b1),
        .fault(fault1), .fault_cause(cause1), .count());
    // second check: looks at pc, which holds the target one cycle later
    cfi_return_check2 second (.clk(clk), .resetn(resetn), .push_valid(push), .push_addr(push_addr),
        .jump_now(jump), .is_ret(is_ret), .pc(pc), .cfi_on(1'b1), .fault(fault2));
    always @(posedge clk) if (jump) pc <= target;

    reg  ret_fault_q = 0;           // first check's bad return, one cycle later
    wire expected = ret_fault_q || (fault1 && cause1 == 2'd3);
    integer errors = 0, faults = 0;
    always @(posedge clk) ret_fault_q <= resetn && fault1 && cause1 != 2'd3;
    always @(negedge clk) if (resetn) begin
        if (fault2 !== expected) begin
            errors = errors + 1;
            if (errors < 10) $display("FAIL at %0t: expected=%b second=%b", $time, expected, fault2);
        end
        if (fault2 === 1'b1) faults = faults + 1;
    end

    integer n, r, calls = 0, rets = 0, others = 0;
    initial begin
        repeat (3) @(negedge clk);
        resetn = 1;
        for (n = 0; n < 20000; n = n + 1) begin
            // slow drift between mostly calls and mostly returns, so the
            // stack is sometimes empty and sometimes full
            r = $urandom % 100;
            if (r < 10) begin                                   // a jump that is not a return
                target = $urandom; jump = 1; others = others + 1;
                @(negedge clk) jump = 0;
            end else if ((r % 10) < ((n / 200) % 2 ? 6 : 3)) begin  // call
                push_addr = $urandom & ~32'd3; push = 1; calls = calls + 1;
                @(negedge clk) push = 0;
            end else begin                                      // return
                is_ret = 1;
                @(negedge clk);                                 // decoded one cycle before the jump
                target = first.top_value;                       // the correct address...
                if ($urandom % 4 == 0) target = target ^ (32'd1 << ($urandom % 32));  // ...or one wrong bit
                jump = 1; rets = rets + 1;
                @(negedge clk) jump = 0; is_ret = 0;
            end
            repeat (3) @(negedge clk);                          // the core never does these back to back
        end
        $display("%0d calls, %0d returns, %0d other jumps, %0d faults", calls, rets, others, faults);
        if (errors == 0 && faults > 0) $display("PASS: second check agrees with the first, one cycle later");
        else $display("FAIL: %0d differences", errors);
        $finish;
    end
endmodule
