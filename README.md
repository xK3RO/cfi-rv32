# cfi-rv32

Hardware control-flow integrity (CFI) for a small RISC-V core. This project adds a shadow stack and landing pads, based on the RISC-V Zicfiss and Zicfilp extensions, to [PicoRV32](https://github.com/YosysHQ/picorv32) on a Lattice iCE40 UP5K FPGA.

**Research question:** these protections were designed to stop software attacks. Do they still work when the chip is physically glitched, and what does it cost to harden them?

## How it works

- **Shadow stack:** each call saves its return address in a separate 16-entry stack in block RAM. Each return is checked against it.
- **Landing pads:** an indirect jump must land on a landing pad instruction with the right label.
- **On a violation:** the core raises a fault and traps.

## Results so far

Both test attacks are caught on the iCE40UP5K-B-EVN board. With CFI off, both succeed.

| Attack | CFI on | CFI off |
|---|---|---|
| Overwritten return address | caught | succeeds |
| Overwritten function pointer | caught | succeeds |

| Build | Logic cells | Block RAMs | Median Fmax (5 seeds) |
|---|---|---|---|
| Stock PicoRV32 | 1952 | 12 | 25.47 MHz |
| CFI, shadow stack in flip-flops | 3034 | 12 | 23.35 MHz |
| CFI, shadow stack in block RAM ("standard") | 2156 | 14 | 27.07 MHz |
| Hardened CFI | 2343 | 16 | 27.07 MHz |

All builds use the same RAM, pins and clock. Hardening costs about 8.7% more logic cells than standard CFI. Details are in [results/](results/).

Simulated faults, one wrong signal per run (simulation only, not real glitches). Number of runs where the attack still succeeded:

| Attack | Standard CFI (4082 runs) | Hardened CFI (5499 runs) |
|---|---|---|
| Overwritten return address | 47 | 0 |
| Overwritten function pointer | 24 | 0 |

The hardened version has more signals, so it gets more runs. The full list, including every fault that worked, is in [results/sim_faults/tables.md](results/sim_faults/tables.md).

Two simulated faults per run (simulation only). This is a random sample of 20,000 pairs per number, not every pair:

| Attack | Standard CFI | Hardened CFI, same pairs | Hardened CFI, pairs from all its signals |
|---|---|---|---|
| Overwritten return address | 714 | 0 | 5 |
| Overwritten function pointer | 593 | 1 | 11 |

So two faults at once can still beat the hardened version. The pairs that did are listed in [results/sim_faults/two_faults.md](results/sim_faults/two_faults.md). These counts depend on how the pairs are drawn, so they are not the chance that a real glitch works.

A normal program with no attack (simulation only, 1 small C program, not a standard benchmark). It checks for false alarms and counts clock cycles:

| Core | Result | Cycles | vs stock |
|---|---|---|---|
| Stock PicoRV32, program without landing pads | right answer | 85445 | baseline |
| Stock PicoRV32, same program with landing pads | right answer | 90465 | +5.88% |
| Standard CFI (before the fix below) | false alarm | - | - |
| Hardened CFI, CFI on | right answer, no fault | 90465 | +5.88% |

The CFI hardware adds no clock cycles. The whole +5.88% comes from the 941 landing pad instructions the compiler added, and stock PicoRV32 pays the same cost running the same binary. This number depends on how many small functions a program calls.

The test found a false alarm in both CFI versions: when a conditional branch is taken and the next instruction in memory is a return or an indirect jump, the core has already decoded that instruction, and CFI checked the branch as if it were that instruction. The fix checks only jumps made by JALR. The simulated fault results above did not change with the fix. Details: [results/normal_program.md](results/normal_program.md). The logic cell and Fmax numbers above are from before the fix.

## Repository layout

| Folder | Contents |
|---|---|
| `rtl/` | Modified core, shadow stack and landing pad modules |
| `firmware/` | Test programs for the two attacks |
| `sim/` | Simulation testbenches (Icarus Verilog, cocotb) |
| `fpga/` | FPGA builds for the EVN board (Yosys, nextpnr, icestorm) |
| `formal/` | Formal proofs (SymbiYosys) |
| `results/` | Measured area, speed and hardware results |

## Status

- [x] Shadow stack and landing pads in the core
- [x] Both attacks caught in simulation and on hardware
- [x] Shadow stack moved to block RAM
- [x] Sticky fault lock added and checked on the EVN board (not glitched yet)
- [x] 8-bit CFI enable code added: any single flipped bit keeps CFI on in simulation (not glitched yet)
- [x] Every return checked twice, one cycle apart, against two separate copies (not glitched yet)
- [x] Every landing pad checked twice, one cycle apart, with a second decode of the jump (not glitched yet)
- [x] Stock core built in the same top file for a fair area comparison
- [x] Simulated fault campaign, standard vs hardened: [results/sim_faults/tables.md](results/sim_faults/tables.md) (simulation only)
- [ ] Clock glitching with a ChipWhisperer Husky
- [ ] Hardened check, tested with the same glitches
- [x] First formal proof: no fault that flips 1 to 15 of the 16 stored switch bits can silently turn CFI off ([formal/cfi_switch](formal/cfi_switch))
- [x] Second formal proof: once both checks have seen a fault, flipping either stored lock bit cannot unlock the core ([formal/fault_lock](formal/fault_lock))
- [x] Normal program with no attack: no false alarms after the branch fix, CFI hardware adds 0 cycles (simulation only)
- [ ] Power measurements, and formal proofs of the other hardened checks

## Credits

PicoRV32 is by Claire Xenia Wolf and is released under the ISC license.
