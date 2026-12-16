// Zicfilp landing-pad checker.
// After an indirect jump (jalr / c.jr / c.jalr whose rs1 is not x1, x5 or x7),
// the next instruction fetched must be "lpad" (auipc x0, label), 4-byte aligned,
// and its label must be 0 (wildcard) or match x7[31:12]. Anything else is a fault.
module cfi_landing_pad (
    input  wire        clk,
    input  wire        resetn,
    input  wire        cfi_enable,     // 1 = CFI on, 0 = off (same bitstream)
    input  wire        indirect_jump,  // 1-cycle pulse: a checked indirect jump just ran
    input  wire        fetch_valid,    // 1-cycle pulse: a new instruction was fetched
    input  wire [31:0] fetch_insn,     // the fetched instruction word
    /* verilator lint_off UNUSEDSIGNAL */
    input  wire [31:0] fetch_pc,       // its address (only [1:0] is checked; full PC kept for debug)
    /* verilator lint_on UNUSEDSIGNAL */
    input  wire [19:0] x7_label,       // copy of x7[31:12], the expected label
    output reg         fault,          // pulses 1 on a bad landing
    output reg  [1:0]  fault_cause
);
    localparam CAUSE_NONE      = 2'd0;
    localparam CAUSE_NOT_LPAD  = 2'd1;  // landed on something that isn't lpad
    localparam CAUSE_MISALIGN  = 2'd2;  // lpad at an address not divisible by 4
    localparam CAUSE_LABEL     = 2'd3;  // lpad label doesn't match x7

    // lpad = auipc with rd = x0: opcode 0010111, bits [11:7] all zero
    wire is_lpad  = (fetch_insn[6:0] == 7'b0010111) && (fetch_insn[11:7] == 5'd0);
    wire aligned  = (fetch_pc[1:0] == 2'b00);
    wire [19:0] lpad_label = fetch_insn[31:12];
    wire label_ok = (lpad_label == 20'd0) || (lpad_label == x7_label);

    reg elp;  // "expecting landing pad": the next fetch must be an lpad

    always @(posedge clk) begin
        fault       <= 1'b0;
        fault_cause <= CAUSE_NONE;
        if (!resetn) begin
            elp <= 1'b0;
        end else if (indirect_jump) begin
            elp <= cfi_enable;              // only arm the check when CFI is on
        end else if (fetch_valid && elp) begin
            elp <= 1'b0;                    // one check per indirect jump
            if (!is_lpad) begin
                fault       <= 1'b1;
                fault_cause <= CAUSE_NOT_LPAD;
            end else if (!aligned) begin
                fault       <= 1'b1;
                fault_cause <= CAUSE_MISALIGN;
            end else if (!label_ok) begin
                fault       <= 1'b1;
                fault_cause <= CAUSE_LABEL;
            end
        end
    end
endmodule
