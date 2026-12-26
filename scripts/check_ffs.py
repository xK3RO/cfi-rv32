# Check that synthesis kept the redundant flip-flops of the hardened CFI logic,
# and that no two of these registers share a flip-flop.
# usage: python3 check_ffs.py top_on_fptr_ext_bram.json
import json, sys
top = json.load(open(sys.argv[1]))["modules"]["evn_cfi_top"]
nets, cells = top["netnames"], top["cells"]
# every net bit that is the output (Q) of a flip-flop
ff_out = {c["connections"]["Q"][0] for c in cells.values() if c["type"].startswith("SB_DFF")}

# (names, bits). One wire can have several names, and different Yosys versions
# keep different ones, so any of the listed names will do.
REGISTERS = [
    (["cpu.cfi_en.code"], 8), (["cpu.cfi_en_b.code"], 8),
    (["cpu.cfi_ss.fault", "cpu.cfi_ss_fault"], 1), (["cpu.cfi_ss2.fault", "cpu.cfi_ss2_fault"], 1),
    (["cpu.cfi_ss2.count"], 5),
    (["cpu.cfi_dec2.is_ret", "cpu.cfi_ret_b"], 1), (["cpu.cfi_dec2.is_indirect", "cpu.cfi_indirect_b"], 1),
    (["cpu.cfi_lp.elp"], 1), (["cpu.cfi_lp.fault", "cpu.cfi_lp_fault"], 1),
    (["cpu.cfi_x7_label", "cpu.cfi_lp.x7_label"], 20),
    (["cpu.cfi_lp2.armed_n"], 1), (["cpu.cfi_lp2.fault", "cpu.cfi_lp2_fault"], 1),
    (["cpu.cfi_lp2.label_inv"], 20),
    (["cpu.cfi_lock.lock_a"], 1), (["cpu.cfi_lock.lock_b"], 1),
]
ok = True
used = set()                           # flip-flops already counted
for names, want in REGISTERS:
    name = next((n for n in names if n in nets), names[0])
    ffs = set(nets[name]["bits"]) & ff_out if name in nets else set()
    shared = len(ffs & used)
    used |= ffs
    good = len(ffs) == want and not shared
    ok = ok and good
    print(f"{name}: {len(ffs)} of {want} flip-flops {'OK' if good else f'SHARED ({shared})' if shared else 'MISSING'}")
print("PASS" if ok else "FAIL: synthesis removed or shared redundant flip-flops")
sys.exit(0 if ok else 1)
