#!/bin/sh
python3 ~/cfi-rv32/scripts/pad_hex.py ~/cfi-rv32/sim/attack/build/attack.hex || exit 1
# usage: ./build.sh on   or   ./build.sh off
set -e
DEF=""; [ "$1" = "off" ] && DEF="-DCFI_OFF"
yosys -q -l yosys_$1.log -p "read_verilog $DEF evn_cfi_top.v ../../rtl/picorv32_cfi.v ../../rtl/cfi_shadow_stack.v ../../rtl/cfi_landing_pad.v; synth_ice40 -top evn_cfi_top -json top_$1.json"
nextpnr-ice40 --up5k --package sg48 --json top_$1.json --pcf evn.pcf --asc top_$1.asc --freq 12 -l pnr_$1.log -q
icepack top_$1.asc top_$1.bin
grep -A3 "Device utilisation" pnr_$1.log | head -4
grep "Max frequency" pnr_$1.log | tail -1
