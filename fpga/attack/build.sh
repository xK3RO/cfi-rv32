#!/bin/sh
# usage: ./build.sh <on|off> [attack|fptr] [ext|osc] [bram|ff]
#   attack = return-address attack (default), fptr = function-pointer attack
#   ext = clock, reset and CFI switch come from the Husky (default)
#   osc = EVN's own 12 MHz oscillator, no wires needed; on/off is fixed at build time
#   bram = shadow stack in block RAM (default), ff = in flip-flops
set -e
CFI=${1:-on}; PROG=${2:-attack}; CLK=${3:-ext}; SS=${4:-bram}
NAME=${CFI}_${PROG}_${CLK}_${SS}
DEF=""
[ "$CFI"  = "off"  ] && DEF="$DEF -DCFI_OFF"
[ "$PROG" = "fptr" ] && DEF="$DEF -DFPTR"
[ "$CLK"  = "osc"  ] && DEF="$DEF -DSTANDALONE"
[ "$SS"   = "ff"   ] && DEF="$DEF -DSS_FF"
python3 ~/cfi-rv32/scripts/pad_hex.py ~/cfi-rv32/sim/attack/build/$PROG.hex
yosys -q -l yosys_$NAME.log -p "read_verilog $DEF evn_cfi_top.v ../../rtl/picorv32_cfi.v ../../rtl/cfi_shadow_stack.v ../../rtl/cfi_shadow_stack_bram.v ../../rtl/cfi_landing_pad.v; synth_ice40 -top evn_cfi_top -json top_$NAME.json"
nextpnr-ice40 --up5k --package sg48 --json top_$NAME.json --pcf evn.pcf --asc top_$NAME.asc --freq 12 -l pnr_$NAME.log -q
icepack top_$NAME.asc top_$NAME.bin
echo "built top_$NAME.bin"
grep -A3 "Device utilisation" pnr_$NAME.log | head -4
grep "Max frequency" pnr_$NAME.log | tail -1
