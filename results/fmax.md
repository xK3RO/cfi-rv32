# Fmax (nextpnr-ice40, UP5K sg48, 5 seeds)

| Build | Seeds 1-5 (MHz) | Median | LC |
|---|---|---|---|
| Stock PicoRV32 (Dec 9) | 25.91, 27.19, 25.87, 26.75, 26.37 | 26.37 | 1922 |
| CFI, shadow stack + landing pad, Husky ext clock (Dec 17) | 23.50, 22.94, 24.66, 23.17, 23.35 | 23.35 | 3034 |

CFI median is about 11.5% lower than stock. Both pass the 12 MHz target.
