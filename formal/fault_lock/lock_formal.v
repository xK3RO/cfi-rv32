// Formal proof for the sticky fault lock (rtl/cfi_fault_lock.v).
//
// The solver chooses when each set of checks reports a fault (fault_a, fault_b)
// and may flip a stored lock bit in any cycle after reset.
//
// Claims, for runs of any length:
//   1. No fault and no flip: the core is never locked.
//   2. No flip: a fault from EITHER set of checks locks the core from the next
//      cycle until reset.
//   3. At most one flip: once BOTH sets have reported a fault, the core stays
//      locked until reset. One flip without any fault locks it too (fail safe).
//
// NOT covered: whether the checks report the fault, faults on the locked wire
// or in the core's trap logic, and glitches during reset.
module lock_formal (
    input wire       clk,
    input wire       resetn,
    input wire       fault_a,
    input wire       fault_b,
    input wire [1:0] flip
);
    wire locked;
    cfi_fault_lock lock (.clk(clk), .resetn(resetn), .fault_a(fault_a), .fault_b(fault_b),
                         .flip(flip), .locked(locked));

    // Reset: low in the first cycle, then high for the rest of the run.
    reg started = 0;
    always @(posedge clk) started <= 1;
    always @* assume (resetn == started);

    // What has happened in earlier cycles
    reg       seen_a = 0, seen_b = 0;
    reg [1:0] flips = 0;            // number of flipped bits, stops at 3
    wire [2:0] flips_next = flips + flip[0] + flip[1];
    always @(posedge clk) if (resetn) begin
        if (fault_a) seen_a <= 1;
        if (fault_b) seen_b <= 1;
        flips <= flips_next > 3 ? 2'd3 : flips_next[1:0];
    end

    always @* if (resetn) begin
        if (!seen_a && !seen_b && flips == 0) no_false_alarm:  assert (!locked);
        if ((seen_a || seen_b) && flips == 0) either_locks:    assert (locked);
        if (seen_a && seen_b && flips <= 1)   one_flip_holds:  assert (locked);
        if (!seen_a && !seen_b && flips == 1) flip_fails_safe: assert (locked);

        // Limits: these really can happen.
        one_check_one_flip_unlocks: cover (seen_a && !seen_b && flips == 1 && !locked);
        two_flips_unlock:           cover (seen_a && seen_b && flips == 2 && !locked);
    end
endmodule
