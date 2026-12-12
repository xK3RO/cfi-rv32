# Pad a $readmemh hex file to N words with zeros.
# iCE40 BRAM init is loaded in 16-word chunks; undefined words in a chunk
# corrupt the whole chunk on hardware, so every word must be defined.
import sys
path, n = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 1024
w = open(path).read().split()
if len(w) > n: sys.exit(f"{path}: {len(w)} words > {n}, program too big for RAM")
open(path, "w").write("\n".join(w + ["00000000"] * (n - len(w))) + "\n")
print(f"{path}: padded {len(w)} -> {n} words")
