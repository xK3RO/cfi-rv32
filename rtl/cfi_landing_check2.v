// Second landing pad check (hardened check, step 4).
//
// Problem it fixes: the landing pad was checked once, in one clock cycle. One
// flipped bit in elp ("expecting a landing pad") or in its fault flip-flop let
// a corrupted function pointer through.
//
// Fix: check every indirect jump a second time, one clock cycle later, using
// separate hardware.
//
// What is different from the first check (cfi_landing_pad.v):
//                       first check              second check
//   when                instruction arrives      one cycle later
//   "expecting" flag    elp, 1 = expecting       armed_n, 0 = expecting
//   "is it an lpad?"    from the memory word     from the core's own decoder:
//                                                what the core will really run
//   expected label      copy of x7               separate copy, bits inverted
//   indirect jump?      core's decoder           cfi_jump_decode2
//   on/off              enable code A            enable code B
//
// The core still traps before the instruction at the bad address has any
// effect: the fault comes while its registers are being read.
module cfi_landing_check2 (
    input  wire        clk,
    input  wire        resetn,
    input  wire        cfi_on,
    input  wire        jump_now,     // the core is loading a jump target in this cycle
    input  wire        is_indirect,  // that jump needs a landing pad
    input  wire        decoded_now,  // the core has just decoded a new instruction
    input  wire        is_auipc,     // core's decoder: opcode is auipc
    input  wire [4:0]  rd,           // core's decoder: destination register
    input  wire [19:0] insn_label,   // bits 31:12 of the instruction the core holds
    input  wire [1:0]  pc_low,       // its address, lowest 2 bits
    input  wire        x7_write,     // the core is writing x7
    input  wire [19:0] x7_value,     // bits 31:12 of the value
    output reg         fault         // 1-cycle pulse
);
    reg        armed_n;              // 0 = the next instruction must be an lpad
    reg [19:0] label_inv;            // inverted copy of x7[31:12]

    // lpad = auipc with rd = x0, on a 4-byte boundary, with label 0 or x7's label
    wire is_lpad  = is_auipc && (rd == 5'd0);
    wire label_ok = (insn_label == 20'd0) || ((insn_label ^ label_inv) == 20'hFFFFF);
    wire good     = is_lpad && (pc_low == 2'b00) && label_ok;

    always @(posedge clk) begin
        fault <= 1'b0;
        if (x7_write) label_inv <= ~x7_value;
        if (!resetn) begin
            armed_n   <= 1'b1;
            label_inv <= 20'hFFFFF;
        end else if (jump_now && is_indirect) begin
            armed_n <= 1'b0;
        end else if (decoded_now && !armed_n) begin
            armed_n <= 1'b1;         // one check per indirect jump
            if (!good) fault <= cfi_on;
        end
    end
endmodule
