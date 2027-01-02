# Startup for the normal (non-attack) program.
# Calls main, then stores main's return value (the answer) at 0x20000000.
# The testbench checks that value and ends the simulation there.
    .section .text.start
    .global _start
_start:
    li   sp, 0x1000        # stack pointer = top of 4 KB RAM
    call main              # pushes a return address on the shadow stack
    li   t0, 0x20000000
    sw   a0, 0(t0)         # answer -> testbench, ends the simulation
1:  j    1b
