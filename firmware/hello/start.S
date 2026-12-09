    .section .text.start
    .global _start
_start:
    li   sp, 0x1000        # stack pointer = top of 4 KB RAM
    call main
    li   t0, 0x20000000    # testbench treats a store here as "end sim"
    sw   zero, 0(t0)
1:  j    1b                # loop forever on the FPGA
