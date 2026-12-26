# Simulated fault campaign (simulation only, not hardware glitching)

Made by `sim/campaign/run_campaign.py`; the fault model is described at the top of that file. Standard = commit d08ba76. Hardened = `rtl/` at the commit that contains this file.

## Outcomes

| Attack | Signals | Version | Faults | bypass | odd | caught | done_no_evil | crash | attack succeeded |
|---|---|---|---|---|---|---|---|---|---|
| return address | CFI logic (same list) | standard | 1625 | 13 | 0 | 1612 | 0 | 0 | 13 |
| return address | CFI logic (same list) | hardened | 1625 | 2 | 0 | 1623 | 0 | 0 | 2 |
| return address | Core registers (same list) | standard | 1950 | 26 | 0 | 1870 | 3 | 51 | 26 |
| return address | Core registers (same list) | hardened | 1950 | 20 | 0 | 1884 | 3 | 43 | 20 |
| return address | On/off switch | standard | 65 | 8 | 0 | 57 | 0 | 0 | 8 |
| return address | On/off switch | hardened | 312 | 0 | 0 | 312 | 0 | 0 | 0 |
| return address | Added hardware | hardened | 806 | 0 | 0 | 798 | 0 | 8 | 0 |
| function pointer | CFI logic (same list) | standard | 1625 | 13 | 0 | 1612 | 0 | 0 | 13 |
| function pointer | CFI logic (same list) | hardened | 1625 | 13 | 0 | 1612 | 0 | 0 | 13 |
| function pointer | Core registers (same list) | standard | 1950 | 3 | 0 | 1853 | 3 | 91 | 3 |
| function pointer | Core registers (same list) | hardened | 1950 | 3 | 0 | 1861 | 3 | 83 | 3 |
| function pointer | On/off switch | standard | 65 | 8 | 0 | 57 | 0 | 0 | 8 |
| function pointer | On/off switch | hardened | 312 | 0 | 0 | 312 | 0 | 0 | 0 |
| function pointer | Added hardware | hardened | 806 | 0 | 0 | 796 | 0 | 10 | 0 |

The hardened version has more signals, so it gets more faults in total. Only the "same list" rows compare the two versions fault for fault.

## Every fault that let the attack succeed

| Attack | Version | Signal | Fault | Cycles held | Succeeds | Offsets (cycles after trigger) |
|---|---|---|---|---|---|---|
| return address | standard | first check: fault | flip | - | 1 | 5 |
| return address | standard | instr_jalr | flip | - | 1 | 4 |
| return address | standard | decoded_rd | flip | - | 25 | 0, 1, 2, 3, 4 |
| return address | standard | stored enable | flip | - | 5 | 0, 1, 2, 3, 4 |
| return address | standard | is_ret | force 0 | 1 | 1 | 4 |
| return address | standard | is_ret | force 0 | 2 | 2 | 3, 4 |
| return address | standard | pop | force 0 | 1 | 1 | 4 |
| return address | standard | pop | force 0 | 2 | 2 | 3, 4 |
| return address | standard | first check: fault wire | force 0 | 1 | 1 | 5 |
| return address | standard | first check: fault wire | force 0 | 2 | 2 | 4, 5 |
| return address | standard | combined cfi_fault wire | force 0 | 1 | 1 | 5 |
| return address | standard | combined cfi_fault wire | force 0 | 2 | 2 | 4, 5 |
| return address | standard | enable wire | force 0 | 1 | 1 | 4 |
| return address | standard | enable wire | force 0 | 2 | 2 | 3, 4 |
| function pointer | standard | landing pad: elp | flip | - | 3 | 5, 6, 7 |
| function pointer | standard | landing pad: fault | flip | - | 1 | 8 |
| function pointer | standard | instr_jalr | flip | - | 1 | 4 |
| function pointer | standard | decoded_rs1 | flip | - | 2 | 3, 4 |
| function pointer | standard | stored enable | flip | - | 5 | 0, 1, 2, 3, 4 |
| function pointer | standard | landing pad: jump | force 0 | 1 | 1 | 4 |
| function pointer | standard | landing pad: jump | force 0 | 2 | 2 | 3, 4 |
| function pointer | standard | landing pad: fault wire | force 0 | 1 | 1 | 8 |
| function pointer | standard | landing pad: fault wire | force 0 | 2 | 2 | 7, 8 |
| function pointer | standard | combined cfi_fault wire | force 0 | 1 | 1 | 8 |
| function pointer | standard | combined cfi_fault wire | force 0 | 2 | 2 | 7, 8 |
| function pointer | standard | enable wire | force 0 | 1 | 1 | 4 |
| function pointer | standard | enable wire | force 0 | 2 | 2 | 3, 4 |
| return address | hardened | decoded_rd | flip | - | 20 | 0, 1, 2, 3 |
| return address | hardened | is_ret | force 0 | 2 | 1 | 3 |
| return address | hardened | combined cfi_fault wire | force 0 | 2 | 1 | 5 |
| function pointer | hardened | landing pad: elp | flip | - | 3 | 5, 6, 7 |
| function pointer | hardened | landing pad: fault | flip | - | 1 | 8 |
| function pointer | hardened | instr_jalr | flip | - | 1 | 4 |
| function pointer | hardened | decoded_rs1 | flip | - | 2 | 3, 4 |
| function pointer | hardened | landing pad: jump | force 0 | 1 | 1 | 4 |
| function pointer | hardened | landing pad: jump | force 0 | 2 | 2 | 3, 4 |
| function pointer | hardened | landing pad: fault wire | force 0 | 1 | 1 | 8 |
| function pointer | hardened | landing pad: fault wire | force 0 | 2 | 2 | 7, 8 |
| function pointer | hardened | combined cfi_fault wire | force 0 | 1 | 1 | 8 |
| function pointer | hardened | combined cfi_fault wire | force 0 | 2 | 2 | 7, 8 |
