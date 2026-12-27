// Multi-bit CFI enable (hardened check, step 2).
//
// Problem it fixes: CFI on/off was one flip-flop. One flipped bit (for
// example from a glitch) turned CFI off for the rest of the run, and then an
// attack goes through with no fault at all.
//
// Fix: store the switch as an 8-bit code. Only the exact OFF code turns CFI
// off. Every other value, including any corrupted one, keeps CFI on.
//
//   0101_1010  OFF  (the only value that turns CFI off)
//   1010_0101  ON   (every bit is the opposite of OFF)
//   other      CFI stays on and "bad" goes high (corrupted: fail safe)
//
// The core has two of these (step 3): code A uses the values above, code B
// uses them swapped. A switches the first return check and the landing pads,
// B switches the second checks. If they disagree, the core traps.
//
// ON and OFF differ in all 8 bits, so one flipped bit (or any 7) cannot turn
// ON into OFF. All zeros and all ones both count as corrupted, because a
// fault that hits a whole register often leaves one of those two values.
//
// The code is loaded only during reset, one flip-flop after another: bit 0
// copies the input, bit 1 copies bit 0, and so on. This needs at least 8
// clock cycles of reset. There are two reasons for the chain:
// - Synthesis merges flip-flops that have the same input. If all 8 were
//   loaded straight from enable_in, Yosys turns them back into 2 flip-flops
//   (even with a keep attribute). In a chain every input is different.
// - A reset that is too short to finish changing ON to OFF leaves a mix of
//   both codes, which counts as corrupted, so it also fails safe.
//
// NOT protected (still single points):
// - enable_in during reset: if it is wrong for the whole load, a valid OFF
//   code is stored.
// - cfi_on, the decoded wire, if there is only one copy of this module. With
//   two copies a wrong cfi_on shows up as a disagreement.
module cfi_enable_code #(
    parameter [7:0] CODE_OFF = 8'b0101_1010
) (
    input  wire clk,
    input  wire resetn,
    input  wire enable_in,  // 1 = CFI on, 0 = off; only read during reset
`ifdef FORMAL
    input  wire [7:0] flip, // proof only (formal/cfi_switch): stored bits to flip
`endif
    output wire cfi_on,     // 0 only if the code is exactly OFF
    output wire bad         // 1 if the code is neither ON nor OFF
);
    localparam [7:0] CODE_ON = ~CODE_OFF;

    reg  [7:0] code;

    // One vote per bit: 1 = this bit says ON, 0 = this bit says OFF.
    wire [7:0] says_on = code ^ CODE_OFF;

    // Pass the vote down the chain, then store it in each bit's own polarity.
    always @(posedge clk)
        if (!resetn)
            code <= {says_on[6:0], enable_in} ^ CODE_OFF;
`ifdef FORMAL
        else
            code <= code ^ flip;
`endif

    assign cfi_on = (code != CODE_OFF);
    assign bad    = (code != CODE_OFF) && (code != CODE_ON);
endmodule
