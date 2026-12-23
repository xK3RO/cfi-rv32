# Attacks on EVN hardware (iCE40UP5K-B-EVN)

On-board 12 MHz oscillator builds (`osc`), no external wires. LED colors read by eye.

| Attack | Shadow stack | CFI on | CFI off | Date |
|---|---|---|---|---|
| Return address | flip-flops | purple | green | Dec 12 |
| Function pointer | flip-flops | purple | green | Dec 17 |
| Return address | block RAM | purple | green | Dec 22 |
| Function pointer | block RAM | purple | green | Dec 22 |

- Purple = red (CFI fault seen) + blue (CPU trapped): the attack was caught.
- Green = the program ran to the end with no fault: the attack was not stopped.

Rebuild with `fpga/attack/build.sh <on|off> <attack|fptr> osc <bram|ff>`.
