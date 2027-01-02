#!/bin/sh
# Build the normal program (firmware/normal) two ways, plus its right answer.
#   build/normal_lpad.hex   landing pads on (-fcf-protection=branch): the compiler
#                           puts "lpad 0" (= auipc x0, 0) at every function start
#   build/normal_plain.hex  same code, no landing pads
#   build/expected.txt      the answer, from the same C file compiled for this computer
#   build/branch.hex        firmware/branch: taken branches right before a ret or
#                           an indirect jump (answer 600d)
# "lpad" is a no-op on a core without Zicfilp, so stock PicoRV32 can run both.
# usage: scripts/build_normal.sh
set -e
cd "$(dirname "$0")/.."
PATH="$PATH:$HOME/tools/xpack-riscv-none-elf-gcc-15.2.0-1/bin"
CROSS=${CROSS:-riscv-none-elf-}
SRC="firmware/normal/start.S firmware/normal/normal.c"
OUT=sim/normal/build
mkdir -p $OUT
CFLAGS="-mabi=ilp32 -Os -ffreestanding -nostdlib -Wl,-T,firmware/normal/link.ld"
for v in lpad plain; do
    if [ $v = lpad ]; then FLAGS="-march=rv32i_zicfilp -fcf-protection=branch"; else FLAGS="-march=rv32i"; fi
    ${CROSS}gcc $FLAGS $CFLAGS $SRC -o $OUT/normal_$v.elf
    ${CROSS}objdump -d $OUT/normal_$v.elf > $OUT/normal_$v.dis
    ${CROSS}objcopy -O binary $OUT/normal_$v.elf $OUT/normal_$v.bin
    python3 -c "
import sys
data = open(sys.argv[1], 'rb').read()
for i in range(0, len(data), 4):
    print('%08x' % int.from_bytes(data[i:i+4], 'little'))
" $OUT/normal_$v.bin > $OUT/normal_$v.hex
    python3 scripts/pad_hex.py $OUT/normal_$v.hex
    echo "normal_$v: $(grep -c 'lpad' $OUT/normal_$v.dis) lpad instructions, $(grep -cE 'jalr|jr' $OUT/normal_$v.dis) jalr/jr instructions"
done
${CROSS}gcc -march=rv32i -mabi=ilp32 -nostdlib -Wl,-Ttext=0 firmware/branch/branch.S -o $OUT/branch.elf
${CROSS}objcopy -O binary $OUT/branch.elf $OUT/branch.bin
python3 -c "
import sys
data = open(sys.argv[1], 'rb').read()
for i in range(0, len(data), 4):
    print('%08x' % int.from_bytes(data[i:i+4], 'little'))
" $OUT/branch.bin > $OUT/branch.hex
python3 scripts/pad_hex.py $OUT/branch.hex
cc -DHOST -O2 -o $OUT/normal_host firmware/normal/normal.c
$OUT/normal_host > $OUT/expected.txt
echo "expected answer: $(cat $OUT/expected.txt)"
