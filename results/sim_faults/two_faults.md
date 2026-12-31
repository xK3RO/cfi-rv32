# Two simulated faults per run (simulation only, not hardware glitching)

Made by `sim/campaign/run_campaign.py --two-faults`. Standard = commit d08ba76. Hardened = `rtl/` at the commit that contains this file.

This is a random sample, not every pair: 20000 pairs per row, fixed seed. "Same list" rows use exactly the same pairs on both versions, only on signals that both versions have. The other rows also draw from the hardware that hardening added. One fault is often enough on the standard version, so many of its pairs succeed because of only one of the two. The rates depend on how the pairs are drawn, so they are not the chance that a real glitch works.

## Results

| Attack | Signals drawn from | Version | Pairs | attack succeeded | Rate | 95% interval |
|---|---|---|---|---|---|---|
| return address | same list | standard | 20000 | 714 | 3.57% | 3.32 to 3.84% |
| return address | same list | hardened | 20000 | 0 | 0.00% | 0.00 to 0.02% |
| return address | all hardened signals | hardened | 20000 | 5 | 0.03% | 0.01 to 0.06% |
| function pointer | same list | standard | 20000 | 593 | 2.96% | 2.74 to 3.21% |
| function pointer | same list | hardened | 20000 | 1 | 0.01% | 0.00 to 0.03% |
| function pointer | all hardened signals | hardened | 20000 | 11 | 0.06% | 0.03 to 0.10% |

## Pairs that beat the hardened version (both hardened samples together)

| Attack | First signal | Second signal | Successes |
|---|---|---|---|
| function pointer | landing pad: elp flip | second decode: is_indirect flip | 5 |
| function pointer | landing pad: elp flip | second landing check: armed_n flip | 2 |
| function pointer | decoded_rd flip | instr_jalr flip | 1 |
| function pointer | decoded_rs1 flip | second landing check: armed_n flip | 1 |
| function pointer | instr_jalr flip | second landing check: armed_n flip | 1 |
| function pointer | landing pad: fault wire force 0 | second check: jump force 0 | 1 |
| function pointer | landing pad: fault wire force 0 | second decode: is_indirect flip | 1 |
| return address | decoded_rd flip | second decode: is_ret flip | 4 |
| return address | first check: fault flip | second check: fault flip | 1 |
