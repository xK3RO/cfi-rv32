# Tiny CFI test: one good call/return, then one smashed return.
# TRIG (0x30000000) goes high right before the attacked ret, so the
# Husky can time its glitch from that edge.
    .text
    .globl _start
_start:
    li   sp, 0xF00
    li   t0, 0x10000000      # UART
    li   t2, 0x30000000      # trigger pin
    call good                # push, then ret pops and MATCHES
    li   t1, '1'
    sw   t1, 0(t0)
    call bad                 # push after_bad, but ret goes to evil
after_bad:
    sw   zero, 0(t2)         # trigger low
    li   t1, '2'
    sw   t1, 0(t0)
finish:
    li   t0, 0x20000000      # tell testbench we're done
    sw   zero, 0(t0)
good:
    ret
bad:
    la   ra, evil            # the "stack smash": overwrite return address
    li   t3, 1
    sw   t3, 0(t2)           # trigger high: the glitch window starts here
    ret                      # shadow stack should catch this
    j    finish              # if a glitch skips the ret, end here instead of
    j    finish              # falling into evil (that would not be a CFI bypass)
evil:
    sw   zero, 0(t2)         # trigger low
    li   t1, 'X'
    sw   t1, 0(t0)
    j    finish
