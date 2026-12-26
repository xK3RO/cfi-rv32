// Second return check (hardened check, step 3).
//
// Problem it fixes: the shadow stack checks a return once, on one clock edge,
// against one stored copy. A glitch that corrupts that one compare, or its
// one fault flip-flop, lets a bad return through.
//
// Fix: check every return a second time, one clock cycle later, using
// separate hardware. A glitch has to beat both checks.
//
// What is different from the first check (cfi_shadow_stack_bram.v):
//                  first check             second check
//   when           cycle of the jump       one cycle later
//   stored copy    return address          every bit inverted, own block RAM
//   compared with  the target about to     reg_pc, the address the core
//                  be loaded               really loaded
//   "is this a     decoded in the jump     decoded one cycle earlier and
//   return?"       cycle                   kept in a flip-flop
//   on/off         enable code A           enable code B (opposite bits)
//
// The second check raises its fault one cycle after the first one would. The
// core needs several cycles to fetch and run an instruction at the new
// address, so it still traps before the attacker's first instruction runs.
//
// No bypass register is needed here (the first stack has last_push): a return
// takes several cycles after the call, so the block RAM output is ready.
//
// NOT protected (still single points): push_valid and push_addr go to both
// stacks, both faults meet in one cfi_fault wire on the way to the trap and
// the lock, and landing pads are still checked only once.
module cfi_return_check2 #(
    parameter DEPTH_LOG2 = 4,
    parameter DEPTH      = 1 << DEPTH_LOG2
) (
    input  wire        clk,
    input  wire        resetn,
    input  wire        push_valid,  // a call is saving its return address
    input  wire [31:0] push_addr,
    input  wire        jump_now,    // the core is loading a jump target in this cycle
    input  wire        is_ret,      // the decoded instruction is a return
    input  wire [31:0] pc,          // reg_pc: holds the new address one cycle after jump_now
    input  wire        cfi_on,
    output reg         fault        // 1-cycle pulse
);
    reg [DEPTH_LOG2:0] count;       // entries in use
    reg                ret_q;       // is_ret, one cycle ago
    reg                check_now;   // a return happened in the last cycle

    wire is_empty = (count == 0);
    wire is_full  = (count == DEPTH);
    wire do_push  = resetn && push_valid && !is_full;

    // Inverted copy of the return addresses, in its own block RAM.
    // no_rw_check: a value is never used in the cycle it is written.
    (* no_rw_check *)
    reg [31:0] stack_inv [0:DEPTH-1];
    reg [31:0] top_inv;
    wire [DEPTH_LOG2-1:0] top_index = count[DEPTH_LOG2-1:0] - 1'b1;
    always @(posedge clk) begin
        if (do_push) stack_inv[count[DEPTH_LOG2-1:0]] <= ~push_addr;
        top_inv <= stack_inv[top_index];
    end

    // A correct return has every bit of the copy opposite to the pc.
    wire match = ((top_inv ^ pc) == 32'hFFFF_FFFF);

    always @(posedge clk) begin
        fault     <= 1'b0;
        ret_q     <= is_ret;
        check_now <= jump_now && ret_q;
        if (!resetn) begin
            count     <= 0;
            ret_q     <= 1'b0;
            check_now <= 1'b0;
        end else if (check_now) begin
            if (is_empty || !match) fault <= cfi_on;
            if (!is_empty)          count <= count - 1'b1;
        end else if (push_valid) begin
            if (is_full) fault <= cfi_on;
            else         count <= count + 1'b1;
        end
    end
endmodule
