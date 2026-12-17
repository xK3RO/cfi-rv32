# Landing-pad (Zicfilp) test: one good indirect call, then a corrupted
# function pointer. TRIG (0x30000000) goes high before the bad call.
    .text
    .globl _start
_start:
    li   sp, 0xF00
    li   t0, 0x10000000      # UART
    li   t2, 0x30000000      # trigger pin
    la   t1, good_fn         # function pointer in t1 (x6)
    jalr ra, 0(t1)           # indirect call: lands on lpad, OK
    li   t1, '1'
    sw   t1, 0(t0)
    la   t1, evil_body       # "corrupted" pointer: skips the lpad
    li   t3, 1
    sw   t3, 0(t2)           # trigger high
    jalr ra, 0(t1)           # landing pad check should catch this
    sw   zero, 0(t2)         # (never reached in either case)
    li   t1, '2'
    sw   t1, 0(t0)
finish:
    li   t0, 0x20000000      # tell testbench we're done
    sw   zero, 0(t0)
good_fn:
    auipc zero, 0            # lpad 0 (label 0 = any caller)
    ret
evil_fn:
    auipc zero, 0            # lpad 0: the real entry of evil_fn
evil_body:
    sw   zero, 0(t2)         # trigger low
    li   t1, 'X'
    sw   t1, 0(t0)
    j    finish
