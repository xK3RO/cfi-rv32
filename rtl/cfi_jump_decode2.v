// Second, separate decode of returns and indirect jumps (hardened check, step 4).
//
// Problem it fixes: the first checks ask the core's own decoder "is this
// instruction a return / an indirect jump?". One flipped bit in decoded_rd,
// decoded_rs1 or instr_jalr changes the answer to "no", and then nothing is
// checked at all.
//
// Fix: work out the same answer straight from the instruction word, at the
// moment the core decodes it, and keep it in separate flip-flops. The second
// checks use these. A flip in the core's decoder no longer switches off both.
//
//   return:         jalr x0, rs1 with rs1 = x1 or x5 (also c.jr)
//   indirect jump:  jalr with rs1 not x1, x5 or x7 (also c.jr and c.jalr)
//
// NOT protected (still a single point): insn itself. If the word read from
// memory is wrong, the core and both checks all see the same wrong word.
module cfi_jump_decode2 #(
    parameter COMPRESSED = 0        // 1 if the core runs 16-bit instructions
) (
    input  wire        clk,
    input  wire        resetn,
    input  wire        load,        // the core is decoding insn in this cycle
    input  wire [31:0] insn,
    output reg         is_ret,
    output reg         is_indirect
);
    wire full = (insn[6:0] == 7'b1100111) && (insn[14:12] == 3'b000);
    // c.jr and c.jalr (bit 12 = 1 links to x1): 100x rs1 00000 10, rs1 not 0
    wire comp = COMPRESSED && (insn[1:0] == 2'b10) && (insn[15:13] == 3'b100)
                && (insn[6:2] == 5'd0) && (insn[11:7] != 5'd0);

    wire [4:0] rs1   = full ? insn[19:15] : insn[11:7];
    wire       no_rd = full ? (insn[11:7] == 5'd0) : !insn[12];
    wire       link  = (rs1 == 5'd1) || (rs1 == 5'd5);

    always @(posedge clk) begin
        if (!resetn) begin
            is_ret      <= 1'b0;
            is_indirect <= 1'b0;
        end else if (load) begin
            is_ret      <= (full || comp) && no_rd && link;
            is_indirect <= (full || comp) && !link && (rs1 != 5'd7);
        end
    end
endmodule
