# Attacks on EVN hardware (iCE40UP5K-B-EVN)

On-board 12 MHz oscillator builds (`osc`), no external wires. LED colors read by eye.

| Attack | Shadow stack | CFI on | CFI off | Date |
|---|---|---|---|---|
| Return address | flip-flops | purple | green | Dec 12 |
| Function pointer | flip-flops | purple | green | Dec 17 |
| Return address | block RAM | purple | green | Dec 22 |
| Function pointer | block RAM | purple | green | Dec 22 |
| Return address | block RAM + fault lock | purple | green | Dec 24 |
| Function pointer | block RAM + fault lock | purple | green | Dec 24 |
| Function pointer | block RAM + fault lock + 8-bit enable | purple | green | Dec 24 |
| Function pointer | block RAM, fully hardened (steps 1 to 4, f9b8cb3) | purple | green | Dec 25 |
| Return address | block RAM, hardened + split fault lock (steps 1 to 5, 2132cf7) | purple | green | Dec 30 |
| Function pointer | block RAM, hardened + split fault lock (steps 1 to 5, 2132cf7) | purple | green | Dec 30 |

- Purple = red (CFI fault seen) + blue (CPU trapped): the attack was caught.
- Green = the program ran to the end with no fault: the attack was not stopped.
- The Dec 24, Dec 25 and Dec 30 runs show the hardening does not change normal behavior. They do not test it against glitches yet.

Rebuild with `fpga/attack/build.sh <on|off> <attack|fptr> osc <bram|ff>`.
