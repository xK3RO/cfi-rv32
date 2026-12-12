module cfi_shadow_stack #(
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

    reg [31:0] stack_mem [0:DEPTH-1];

    wire [DEPTH_LOG2-1:0] top_index = count - 1'b1;
    wire [31:0] top_value = stack_mem[top_index];
    wire is_empty = (count == 0);
    wire is_full  = (count == DEPTH);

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
                stack_mem[count[DEPTH_LOG2-1:0]] <= push_addr;
                count <= count + 1'b1;
            end
        end
    end
endmodule
