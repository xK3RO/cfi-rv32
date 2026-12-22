module cfi_shadow_stack_bram #(
    parameter DEPTH_LOG2 = 4,
    parameter DEPTH      = 1 << DEPTH_LOG2
) (
    input  wire        clk,
    input  wire        resetn,
    input  wire        push_valid,
    input  wire [31:0] push_addr,
    input  wire        pop_valid,
    input  wire [31:0] pop_addr,
    input  wire        cfi_enable,   // 1 = CFI on, 0 = off (same bitstream for attack tests)
    output reg         fault,
    output reg  [1:0]  fault_cause,
    output reg  [DEPTH_LOG2:0] count
);
    localparam CAUSE_NONE      = 2'd0;
    localparam CAUSE_MISMATCH  = 2'd1;
    localparam CAUSE_UNDERFLOW = 2'd2;
    localparam CAUSE_OVERFLOW  = 2'd3;

    // no_rw_check: we never use a value read during a write to the same entry
    // (last_push covers it), so Yosys can skip its extra collision logic.
    (* no_rw_check *)
    reg [31:0] stack_mem [0:DEPTH-1];

    wire is_empty = (count == 0);
    wire is_full  = (count == DEPTH);

    wire do_pop  = resetn && pop_valid && !is_empty;
    wire do_push = resetn && push_valid && !pop_valid && !is_full;

    // What count will be after this clock edge
    wire [DEPTH_LOG2:0] next_count = do_push ? count + 1'b1 :
                                     do_pop  ? count - 1'b1 :
                                               count;
    wire [DEPTH_LOG2-1:0] read_index = next_count - 1'b1;

    // Block RAM: one write port, one registered read port
    reg [31:0] ram_q;
    always @(posedge clk) begin
        if (do_push) stack_mem[count[DEPTH_LOG2-1:0]] <= push_addr;
        ram_q <= stack_mem[read_index];
    end

    // Right after a push, ram_q still holds the old value (the RAM was read
    // and written at the same address on the same edge), so keep a copy.
    reg [31:0] last_push;
    reg        pushed;
    always @(posedge clk) begin
        pushed <= do_push;
        if (do_push) last_push <= push_addr;
    end

    wire [31:0] top_value = pushed ? last_push : ram_q;

    always @(posedge clk) begin
        fault       <= 1'b0;
        fault_cause <= CAUSE_NONE;
        if (!resetn) begin
            count <= 0;
        end else if (pop_valid) begin
            if (is_empty) begin
                fault       <= cfi_enable;
                fault_cause <= CAUSE_UNDERFLOW;
            end else begin
                count <= count - 1'b1;
                if (top_value != pop_addr) begin
                    fault       <= cfi_enable;
                    fault_cause <= CAUSE_MISMATCH;
                end
            end
        end else if (push_valid) begin
            if (is_full) begin
                fault       <= cfi_enable;
                fault_cause <= CAUSE_OVERFLOW;
            end else begin
                count <= count + 1'b1;
            end
        end
    end
endmodule
