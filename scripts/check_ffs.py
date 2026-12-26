# Check that synthesis kept the redundant flip-flops of the hardened CFI logic.
# usage: python3 check_ffs.py top_on_fptr_ext_bram.json
import json, sys
cells = json.load(open(sys.argv[1]))["modules"]["evn_cfi_top"]
nets, cells = cells["netnames"], cells["cells"]
# every net bit that is the output (Q) of a flip-flop
ff_out = {c["connections"]["Q"][0] for c in cells.values() if c["type"].startswith("SB_DFF")}
ok = True
for name, want in [("cpu.cfi_en.code", 8), ("cpu.cfi_en_b.code", 8),
                   ("cpu.cfi_ss.fault", 1), ("cpu.cfi_ss2.fault", 1), ("cpu.cfi_ss2.count", 5),
                   ("cpu.cfi_lock.lock_a", 1), ("cpu.cfi_lock.lock_b", 1)]:
    bits = nets[name]["bits"] if name in nets else []
    got = len(set(bits) & ff_out)      # set: two bits sharing one flip-flop count once
    good = got == want and len(bits) == want
    ok = ok and good
    print(f"{name}: {got} of {want} flip-flops {'OK' if good else 'MISSING'}")
print("PASS" if ok else "FAIL: synthesis removed redundant flip-flops")
sys.exit(0 if ok else 1)
