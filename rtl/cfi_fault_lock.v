// Sticky CFI fault lock (hardened check, step 1).
//
// Problem it fixes: cfi_fault is a 1-cycle pulse, and the core goes to trap
// only on that one clock edge. A clock glitch on that edge can make the core
// miss the trap, and then the fault is gone for good.
//
// Fix: the first fault sets a lock that stays set until reset, and the core
// is sent to trap on every cycle the lock is set. Missing one edge no longer
// matters, because the next edge sends it to trap again.
//
// The lock is stored two-rail, in two flip-flops that hold opposite values:
//   lock_a lock_b
//     0      1     OK (the only unlocked state)
//     1      0     locked (normal fault)
//     0      0     locked (corrupted: fail safe)
//     1      1     locked (corrupted: fail safe)
// So a glitch that corrupts either flip-flop can cause a false alarm, but it
// cannot unlock the core. After reset the flip-flops only hold their value
// (no long logic path into them), so they are hard to glitch.
module cfi_fault_lock (
    input  wire clk,
    input  wire resetn,
    input  wire fault_a,    // faults from the first checks
    input  wire fault_b,    // faults from the second checks
`ifdef FORMAL
    input  wire [1:0] flip, // proof only (formal/): {lock_b, lock_a} bits to flip
`endif
    output wire locked      // 1 = a fault happened (or the lock is corrupted)
);
    reg lock_a, lock_b;

    always @(posedge clk) begin
        if (!resetn) begin
            lock_a <= 1'b0;     // OK state
            lock_b <= 1'b1;
        end else begin
            if (fault_a) lock_a <= 1'b1;    // stays until reset
            if (fault_b) lock_b <= 1'b0;
`ifdef FORMAL
            if (flip[0]) lock_a <= !(lock_a | fault_a);
            if (flip[1]) lock_b <= !(lock_b & !fault_b);
`endif
        end
    end

    // Anything other than the exact OK pattern counts as locked.
    assign locked = !(lock_a == 1'b0 && lock_b == 1'b1);
endmodule
