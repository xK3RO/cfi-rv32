# Regression test for a false alarm (no attack in this program).
#
# During a conditional branch, PicoRV32 already fetches and decodes the
# next instruction in memory. If the branch is taken, that instruction is
# thrown away and never runs. Each case below puts a return or an indirect
# jump right after a taken branch, so the thrown-away instruction looks
# like something CFI checks. CFI must not raise a fault for any of them.
# On success the program stores 0x600D at 0x20000000 (tb_normal +EXPECT=600d).
    .text
    .globl _start
_start:
    li   sp, 0xF00
    li   s0, 0
    call skip_ret         # case 1: taken branch over a ret
    la   a5, target
    call skip_call        # case 2: taken branch over jalr ra, a5 (call through a pointer)
    call skip_jump        # case 3: taken branch over jr a5 (indirect jump)
    li   t0, 3
    bne  s0, t0, fail     # all three cases must have run their "taken" path
    li   a0, 0x600D
    j    done
fail:
    li   a0, 0xBAD
done:
    li   t0, 0x20000000
    sw   a0, 0(t0)
1:  j    1b

skip_ret:
    beq  zero, zero, 1f   # always taken
    ret                   # fetched and decoded, then thrown away
1:  addi s0, s0, 1
    ret

skip_call:
    addi sp, sp, -16
    sw   ra, 12(sp)
    beq  zero, zero, 1f   # always taken
    jalr ra, 0(a5)        # thrown away
1:  addi s0, s0, 1
    lw   ra, 12(sp)
    addi sp, sp, 16
    ret

skip_jump:
    li   a4, 1
    bne  a4, zero, 1f     # always taken
    jr   a5               # thrown away
1:  addi s0, s0, 1
    ret

target:
    auipc zero, 0         # lpad 0 (never reached: only the skipped jumps point here)
    ret
