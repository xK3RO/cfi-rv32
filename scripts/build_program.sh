#!/bin/sh
# Assemble one attack program into sim/attack/build/<name>.hex (1024 words).
# usage: scripts/build_program.sh <attack|fptr>
set -e
cd "$(dirname "$0")/.."
PATH="$PATH:$HOME/tools/xpack-riscv-none-elf-gcc-15.2.0-1/bin"
CROSS=${CROSS:-riscv-none-elf-}
OUT=sim/attack/build/$1
mkdir -p sim/attack/build
${CROSS}gcc -march=rv32i -mabi=ilp32 -nostdlib -Wl,-Ttext=0 firmware/$1/$1.S -o $OUT.elf
${CROSS}objcopy -O binary $OUT.elf $OUT.bin
# one 32-bit little-endian word per line
python3 -c "
import sys
data = open(sys.argv[1], 'rb').read()
for i in range(0, len(data), 4):
    print('%08x' % int.from_bytes(data[i:i+4], 'little'))
" $OUT.bin > $OUT.hex
python3 scripts/pad_hex.py $OUT.hex
