# Fmax (nextpnr-ice40, UP5K sg48, 5 seeds)

| Build | Seeds 1-5 (MHz) | Median | LC |
|---|---|---|---|
| Stock PicoRV32 (Dec 9) | 25.91, 27.19, 25.87, 26.75, 26.37 | 26.37 | 1922 |
| CFI, shadow stack + landing pad, Husky ext clock (Dec 17) | 23.50, 22.94, 24.66, 23.17, 23.35 | 23.35 | 3034 |
| CFI, shadow stack in block RAM + landing pad, Husky ext clock (Dec 21) | 26.95, 27.07, 27.55, 27.55, 26.68 | 27.07 | 2156 |

With the flip-flop shadow stack, the CFI median is about 11.5% lower than stock. Moving the stack into block RAM saves 878 LC (3034 to 2156), uses 2 more block RAMs (12 to 14), and raises the median to 27.07 MHz. All builds pass the 12 MHz target.

The stock build uses a simpler top file than the CFI builds, so the comparison with stock is approximate.
