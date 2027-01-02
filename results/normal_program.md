# Normal program: false alarms and cycle cost (simulation only)

Made by `python3 sim/normal/run_normal.py` (after `scripts/build_normal.sh`).
Expected answer from the host computer: `383c9f00`.

| Core | Result | Cycles | vs stock, no lpads | lpads run | Max shadow stack depth |
|---|---|---|---|---|---|
| Stock PicoRV32, no landing pads | PASS | 85445 | +0.00% | 0 | - |
| Stock PicoRV32, with landing pads | PASS | 90465 | +5.88% | 941 | - |
| Standard CFI (d08ba76), CFI on | FALSE ALARM at cycle 18827 | - | - | - | - |
| Standard CFI + branch fix, CFI on | PASS | 90465 | +5.88% | 941 | 9 |
| Hardened CFI (with fix), CFI on | PASS | 90465 | +5.88% | 941 | 9 |
| Hardened CFI (with fix), CFI off | PASS | 90465 | +5.88% | 941 | 9 |

Branch test (firmware/branch), answer 600d:

| Core | Result |
|---|---|
| stock | PASS |
| standard | FALSE ALARM at cycle 25 |
| standard + fix | PASS |
| hardened | PASS |

Notes:
- All rows with landing pads run the same binary. lpad is `auipc x0, 0`, which
  is a normal instruction that does nothing on stock PicoRV32, so the stock
  row with landing pads shows the cost of the extra instructions alone.
- "lpads run" counts fetched lpad instructions. The compiler (GCC 15.2,
  -Os -fcf-protection=branch) puts one at the start of every function that
  could be called through a pointer, including ones only called directly.
- The shadow stack depth counts pushes even with CFI off (the switch only
  stops faults).
- Limits: one small program (recursive quicksort with a compare function
  pointer, recursive tree sum, a switch jump table, calls through a pointer
  table, an indirect tail call), simulated only, with one wait cycle per
  memory access. It is not a standard benchmark like Embench or CoreMark,
  and the lpad cost depends on how many small functions a program calls.
