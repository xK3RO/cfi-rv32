`timescale 1ns/1ps
// Random jumps and landings go to both landing pad checks. The second check
// (with its own jump decode) must give the same answer as the first one,
// exactly one clock cycle later. Also tests cfi_jump_decode2 on random jalr
// instructions, against a plain description of the rule.
module tb_landing_check2;
    reg clk = 0, resetn = 0;
    always #5 clk = ~clk;

    // Small stand-in for the core: its fetch, decoder and pc registers
    reg         fetch = 0, jump = 0, x7_write = 0;
    reg  [31:0] insn = 0, insn_q = 0, pc = 0, x7 = 0, x7_new = 0;
    reg         decoded_now = 0, is_auipc = 0;
    reg  [4:0]  rd = 0;
    always @(posedge clk) begin
        decoded_now <= fetch;
        if (fetch) begin
            insn_q   <= insn;
            is_auipc <= (insn[6:0] == 7'b0010111);
            rd       <= insn[11:7];
        end
        if (x7_write) x7 <= x7_new;
    end

    reg  indirect;                  // the rule, worked out by the testbench
    wire fault1, fault2, dec_ret, dec_indirect;
    cfi_landing_pad first (.clk(clk), .resetn(resetn), .cfi_enable(1'b1), .indirect_jump(jump && indirect),
        .fetch_valid(fetch), .fetch_insn(insn), .fetch_pc(pc), .x7_label(x7[31:12]), .fault(fault1), .fault_cause());
    cfi_jump_decode2 dec (.clk(clk), .resetn(resetn), .load(fetch), .insn(insn), .is_ret(dec_ret), .is_indirect(dec_indirect));
    cfi_landing_check2 second (.clk(clk), .resetn(resetn), .cfi_on(1'b1), .jump_now(jump), .is_indirect(dec_indirect),
        .decoded_now(decoded_now), .is_auipc(is_auipc), .rd(rd), .insn_label(insn_q[31:12]), .pc_low(pc[1:0]),
        .x7_write(x7_write), .x7_value(x7_new[31:12]), .fault(fault2));

    reg fault1_q = 0;
    integer errors = 0, faults = 0, landings = 0;
    always @(posedge clk) fault1_q <= resetn && fault1;
    always @(negedge clk) if (resetn) begin
        if (fault2 !== fault1_q) begin
            errors = errors + 1;
            if (errors < 10) $display("FAIL at %0t: expected=%b second=%b", $time, fault1_q, fault2);
        end
        if (fault2 === 1'b1) faults = faults + 1;
    end

    task fetch_word(input [31:0] word);
        begin
            insn = word; fetch = 1;
            @(negedge clk) fetch = 0;
        end
    endtask

    integer n;
    reg [4:0] rs1, link_rd;
    reg [31:0] word;
    initial begin
        repeat (3) @(negedge clk);
        resetn = 1;
        for (n = 0; n < 20000; n = n + 1) begin
            if ($urandom % 3 == 0) begin                 // new label in x7
                x7_new = $urandom; x7_write = 1;
                @(negedge clk) x7_write = 0;
            end
            // fetch and decode a jalr; x1, x5, x7 and rd = x0 are made common
            rs1     = ($urandom % 2) ? $urandom : (1 + 2 * ($urandom % 4));
            link_rd = ($urandom % 2) ? $urandom : 0;
            fetch_word({12'd0, rs1, 3'b000, link_rd, 7'b1100111});
            indirect = (rs1 != 1 && rs1 != 5 && rs1 != 7);
            if (dec_indirect !== indirect || dec_ret !== (link_rd == 0 && (rs1 == 1 || rs1 == 5))) begin
                errors = errors + 1;
                $display("FAIL: decode of jalr x%0d, x%0d: ret=%b indirect=%b", link_rd, rs1, dec_ret, dec_indirect);
            end
            repeat (2) @(negedge clk);                   // the core reads registers, adds
            jump = 1;
            @(negedge clk) jump = 0;
            pc = ($urandom % 8 == 0) ? $urandom & ~32'd1 : $urandom & ~32'd3;
            repeat (1 + $urandom % 3) @(negedge clk);    // memory answers after a while
            // land on: right label, label 0, one wrong label bit, rd not 0, or anything
            word = {x7[31:12], 5'd0, 7'b0010111};
            case ($urandom % 5)
                1: word[31:12] = 0;
                2: word = word ^ (32'd1 << (12 + $urandom % 20));
                3: word[11:7] = 1 + $urandom % 31;
                4: word = $urandom;
            endcase
            landings = landings + indirect;
            fetch_word(word);
            repeat (3) @(negedge clk);
        end
        $display("%0d jumps, %0d need a landing pad, %0d faults", n, landings, faults);
        if (errors == 0 && faults > 0 && faults < landings) $display("PASS: second check agrees with the first, one cycle later");
        else $display("FAIL: %0d differences", errors);
        $finish;
    end
endmodule
