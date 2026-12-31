# Fmax (nextpnr-ice40, UP5K sg48, 5 seeds)

| Build | Seeds 1-5 (MHz) | Median | LC |
|---|---|---|---|
| Stock PicoRV32 (Dec 9, simpler top, not comparable) | 25.91, 27.19, 25.87, 26.75, 26.37 | 26.37 | 1922 |
| Stock PicoRV32, same top as CFI (Dec 23) | 25.44, 25.90, 25.55, 25.20, 25.47 | 25.47 | 1952 |
| CFI, shadow stack + landing pad, Husky ext clock (Dec 17) | 23.50, 22.94, 24.66, 23.17, 23.35 | 23.35 | 3034 |
| CFI, shadow stack in block RAM + landing pad, Husky ext clock (Dec 21) | 26.95, 27.07, 27.55, 27.55, 26.68 | 27.07 | 2156 |
| Hardened CFI (steps 1 to 4, f9b8cb3), Husky ext clock (Dec 26) | 27.84, 27.79, 26.44, 26.83, 27.30 | 27.30 | 2346 |
| Hardened CFI + split fault lock (steps 1 to 5, 2132cf7), Husky ext clock (Dec 30) | 27.35, 26.83, 27.23, 27.07, 26.04 | 27.07 | 2343 |

With the flip-flop shadow stack, the CFI median is about 8% lower than stock in the same top (23.35 vs 25.47 MHz). Moving the stack into block RAM saves 878 LC (3034 to 2156), uses 2 more block RAMs (12 to 14), and raises the median to 27.07 MHz. All builds pass the 12 MHz target.

Fair comparison (same top file, same RAM, pins, clock, reset and trigger logic, same 5 seeds): CFI with the block RAM shadow stack uses 2156 LC vs 1952 for stock (+204 LC, about +10.5%) and 14 block RAMs vs 12. Its median Fmax is 27.07 MHz vs 25.47 MHz for stock, so CFI did not lower Fmax. nextpnr Fmax depends on placement, so this does not mean CFI makes the core faster.

Cost of hardening: the hardened version (steps 1 to 5) uses 2343 LC and 16 block RAMs, which is +187 LC (about +8.7%) and +2 block RAMs over CFI without hardening, or +391 LC (about +20.0%) and +4 block RAMs over stock. Its median Fmax is 27.07 MHz, the same as without hardening, so no Fmax loss was measured. Splitting the fault lock (step 5) changed the area by only 3 LC, which is within normal tool variation. The top file changed slightly in step 2 (how the CFI switch is stored and how the fault LED is driven), so a few of these LC come from the top file.
