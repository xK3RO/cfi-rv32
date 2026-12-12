# Tiny CFI test: one good call/return, then one smashed return.
    .text
    .globl _start
_start:
    li   sp, 0xF00
    li   t0, 0x10000000      # UART
    call good                # push, then ret pops and MATCHES
    li   t1, '1'
    sw   t1, 0(t0)
    call bad                 # push after_bad, but ret goes to evil
after_bad:
    li   t1, '2'
    sw   t1, 0(t0)
finish:
    li   t0, 0x20000000      # tell testbench we're done
    sw   zero, 0(t0)
good:
    ret
bad:
    la   ra, evil            # the "stack smash": overwrite return address
    ret                      # shadow stack should catch this
evil:
    li   t1, 'X'
    sw   t1, 0(t0)
    j    finish
