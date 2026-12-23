# Fmax (nextpnr-ice40, UP5K sg48, 5 seeds)

| Build | Seeds 1-5 (MHz) | Median | LC |
|---|---|---|---|
| Stock PicoRV32 (Dec 9, simpler top, not comparable) | 25.91, 27.19, 25.87, 26.75, 26.37 | 26.37 | 1922 |
| Stock PicoRV32, same top as CFI (Dec 23) | 25.44, 25.90, 25.55, 25.20, 25.47 | 25.47 | 1952 |
| CFI, shadow stack + landing pad, Husky ext clock (Dec 17) | 23.50, 22.94, 24.66, 23.17, 23.35 | 23.35 | 3034 |
| CFI, shadow stack in block RAM + landing pad, Husky ext clock (Dec 21) | 26.95, 27.07, 27.55, 27.55, 26.68 | 27.07 | 2156 |

With the flip-flop shadow stack, the CFI median is about 8% lower than stock in the same top (23.35 vs 25.47 MHz). Moving the stack into block RAM saves 878 LC (3034 to 2156), uses 2 more block RAMs (12 to 14), and raises the median to 27.07 MHz. All builds pass the 12 MHz target.

Fair comparison (same top file, same RAM, pins, clock, reset and trigger logic, same 5 seeds): CFI with the block RAM shadow stack uses 2156 LC vs 1952 for stock (+204 LC, about +10.5%) and 14 block RAMs vs 12. Its median Fmax is 27.07 MHz vs 25.47 MHz for stock, so CFI did not lower Fmax. nextpnr Fmax depends on placement, so this does not mean CFI makes the core faster.
