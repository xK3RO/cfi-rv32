// Formal proof for the stored CFI on/off switch: two 8-bit codes (A and B) and
// the fault lock, wired the same way as in rtl/picorv32_cfi.v.
//
// Fault model: after reset, the solver may flip ANY of the 16 stored switch
// bits, in ANY pattern, in ANY clock cycle, as often as it likes.
//
// Claim: if the first such event flips fewer than all 16 bits, the alarm is
// already on in the next cycle and the core is locked from the cycle after
// that until reset. So no fault of 1 to 15 bits can silently turn CFI off.
//
// NOT covered: faults in the lock itself, in the wires between the parts, on
// enable_in during reset, or in the clock.
module switch_formal (
    input wire       clk,
    input wire       resetn,
    input wire       enable_in,
    input wire [7:0] flip_a,        // chosen by the solver in every cycle
    input wire [7:0] flip_b
);
    wire on_a, bad_a, on_b, bad_b, locked;
    cfi_enable_code a (.clk(clk), .resetn(resetn), .enable_in(enable_in),
                       .flip(flip_a), .cfi_on(on_a), .bad(bad_a));
    cfi_enable_code #(.CODE_OFF(8'b1010_0101)) b (.clk(clk), .resetn(resetn), .enable_in(enable_in),
                       .flip(flip_b), .cfi_on(on_b), .bad(bad_b));
    wire alarm = bad_a | bad_b | (on_a != on_b);        // same as cfi_en_alarm
    cfi_fault_lock lock (.clk(clk), .resetn(resetn), .fault_a(alarm), .fault_b(alarm), .flip(2'b00), .locked(locked));

    // Reset: low for at least 8 cycles, then high for the rest of the run.
    // enable_in holds still during reset and may do anything after it.
    reg [3:0] reset_cycles = 0;
    reg       released = 0;         // reset has ended
    reg       wanted = 0;           // the setting that was loaded
    always @(posedge clk) begin
        if (!resetn && reset_cycles != 8) reset_cycles <= reset_cycles + 1;
        if (!resetn) wanted   <= enable_in;
        if (resetn)  released <= 1;
    end
    always @* begin
        if (reset_cycles != 8) assume (!resetn);
        if (released)          assume (resetn);
        if (!resetn && reset_cycles != 0) assume (enable_in == wanted);
    end

    // What the solver has done so far
    wire      event_now = resetn && ({flip_a, flip_b} != 16'h0000);
    reg       hit = 0;              // at least one event has happened
    reg       hit_before = 0;       // ... and at least one cycle ago
    reg       all_16 = 0;           // the first event flipped all 16 bits
    always @(posedge clk) begin
        hit_before <= hit;
        if (event_now) hit <= 1;
        if (event_now && !hit) all_16 <= ({flip_a, flip_b} == 16'hFFFF);
    end

    always @* if (resetn) begin
        if (!hit) begin                                 // no fault: works normally
            no_false_alarm: assert (!alarm && !locked);
            switch_correct: assert (on_a == wanted && on_b == wanted);
        end
        if (hit && !all_16) begin                       // any fault of 1 to 15 bits
            fault_seen:     assert (alarm || locked);
            stays_locked:   assert (!hit_before || locked);
        end

        // Reachability: shows the claim is not empty, and that 15 is the limit.
        fault_locks:        cover (wanted && hit_before && !all_16 && locked);
        all_16_turns_off:   cover (wanted && hit_before && all_16 && !on_a && !on_b && !locked);
    end
endmodule
