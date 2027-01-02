#!/usr/bin/env python3
"""Run the normal program (no attack) on every core and print a cycle table.

SIMULATION ONLY (Icarus Verilog, same memory model for every core: one wait
cycle per access). It checks two things:
  1. no false alarms: the right answer, no CFI fault, no trap
  2. cost in clock cycles, from reset to the end of the program

Rows:
  stock, no lpads      unmodified PicoRV32, program built without landing pads
  stock, lpads         same core, program with landing pads. lpad is a no-op
                       there, so this row shows what the extra lpad
                       instructions cost on their own
  standard             CFI before hardening (commit d08ba76), as it was
  standard + fix       the same, with the branch fix (latched_stalu)
  hardened             current rtl/, CFI on and CFI off

Programs: normal (firmware/normal, C) and branch (firmware/branch, asm:
taken branches right before a ret or an indirect jump).

usage: python3 sim/normal/run_normal.py   (after scripts/build_normal.sh)
Writes results/normal_program.md.
"""
import os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
BUILD = os.path.join(HERE, "build")
STANDARD = "d08ba76"     # last commit before any hardening


def sh(*cmd, cwd=HERE):
    return subprocess.run(cmd, cwd=cwd, check=True, capture_output=True, text=True).stdout


def standard_rtl(fixed):
    """Copy the standard RTL out of git into build/, with or without the fix."""
    folder = os.path.join(BUILD, "standard_fix_rtl" if fixed else "standard_rtl")
    os.makedirs(folder, exist_ok=True)
    files = []
    for n in sh("git", "ls-tree", "--name-only", f"{STANDARD}:rtl", cwd=ROOT).split():
        if n != "picorv32_cfi.v" and not re.fullmatch(r"cfi_\w+\.v", n):
            continue
        text = sh("git", "show", f"{STANDARD}:rtl/{n}", cwd=ROOT)
        if fixed and n == "picorv32_cfi.v":
            # same change as in rtl/: only JALR jumps are checked
            text, k = re.subn(r"latched_branch && latched_store && (cfi_is_ret|cfi_is_indirect);",
                              r"latched_branch && latched_store && latched_stalu && \1;", text)
            assert k == 2, "fix did not apply to the standard core"
        files.append(os.path.join(folder, n))
        open(files[-1], "w").write(text)
    return files


def compile_cores():
    rtl = os.path.join(ROOT, "rtl")
    cores = {
        "stock":          ["-DSTOCK", os.path.join(ROOT, "third_party", "picorv32", "picorv32.v")],
        "standard":       standard_rtl(False),
        "standard + fix": standard_rtl(True),
        "hardened":       [os.path.join(rtl, "picorv32_cfi.v")] +
                          [os.path.join(rtl, n) for n in sorted(os.listdir(rtl)) if re.fullmatch(r"cfi_\w+\.v", n)],
    }
    vvp = {}
    for name, files in cores.items():
        vvp[name] = os.path.join(BUILD, name.replace(" + ", "_") + ".vvp")
        sh("iverilog", "-o", vvp[name], *files, "tb_normal.v")   # options first: Mac iverilog stops reading options at the first file
    return vvp


def run(vvp, hexfile, expected, cfi=1):
    out = sh("vvp", "-n", vvp, f"+HEX=build/{hexfile}", f"+EXPECT={expected}", f"+CFI={cfi}")
    m = re.search(r"RESULT .*", out)
    r = dict(kv.split("=") for kv in m.group(0).split()[1:]) if m else {}
    if "PASS" in out:
        r["status"] = "PASS"
    else:
        fault = re.search(r"CFI FAULT at cycle (\d+)", out)
        r["status"] = f"FALSE ALARM at cycle {fault.group(1)}" if fault else \
                      (re.search(r"FAIL.*", out).group(0) if "FAIL" in out else "no result")
    return r


NOTES = """
Notes:
- All rows with landing pads run the same binary. lpad is `auipc x0, 0`, which
  is a normal instruction that does nothing on stock PicoRV32, so the stock
  row with landing pads shows the cost of the extra instructions alone.
- "lpads run" counts fetched lpad instructions. The compiler (GCC 15.2,
  -Os -fcf-protection=branch) puts one at the start of every function that
  could be called through a pointer, including ones only called directly.
- The shadow stack depth counts pushes even with CFI off (the switch only
  stops faults).
- Limits: one small program (recursive quicksort with a compare function
  pointer, recursive tree sum, a switch jump table, calls through a pointer
  table, an indirect tail call), simulated only, with one wait cycle per
  memory access. It is not a standard benchmark like Embench or CoreMark,
  and the lpad cost depends on how many small functions a program calls.
"""


def main():
    expected = open(os.path.join(BUILD, "expected.txt")).read().strip()
    vvp = compile_cores()
    rows = [  # (label, core, hex, cfi)
        ("Stock PicoRV32, no landing pads", "stock", "normal_plain.hex", 1),
        ("Stock PicoRV32, with landing pads", "stock", "normal_lpad.hex", 1),
        ("Standard CFI (d08ba76), CFI on", "standard", "normal_lpad.hex", 1),
        ("Standard CFI + branch fix, CFI on", "standard + fix", "normal_lpad.hex", 1),
        ("Hardened CFI (with fix), CFI on", "hardened", "normal_lpad.hex", 1),
        ("Hardened CFI (with fix), CFI off", "hardened", "normal_lpad.hex", 0),
    ]
    base = None
    lines = ["| Core | Result | Cycles | vs stock, no lpads | lpads run | Max shadow stack depth |",
             "|---|---|---|---|---|---|"]
    for label, core, hexfile, cfi in rows:
        r = run(vvp[core], hexfile, expected, cfi)
        cyc = int(r["cycles"]) if r["status"] == "PASS" else None
        if base is None:
            base = cyc
        pct = f"{100.0 * (cyc - base) / base:+.2f}%" if cyc else "-"
        depth = r.get("max_depth", "-") if core != "stock" and r["status"] == "PASS" else "-"
        lines.append(f"| {label} | {r['status']} | {cyc if cyc else '-'} | {pct} | "
                     f"{r.get('lpads', '-') if cyc else '-'} | {depth} |")

    lines += ["", "Branch test (firmware/branch), answer 600d:", "",
              "| Core | Result |", "|---|---|"]
    for core in ["stock", "standard", "standard + fix", "hardened"]:
        lines.append(f"| {core} | {run(vvp[core], 'branch.hex', '600d')['status']} |")

    table = "\n".join(lines)
    print(table)
    with open(os.path.join(ROOT, "results", "normal_program.md"), "w") as f:
        f.write("# Normal program: false alarms and cycle cost (simulation only)\n\n"
                "Made by `python3 sim/normal/run_normal.py` (after `scripts/build_normal.sh`).\n"
                f"Expected answer from the host computer: `{expected}`.\n\n" + table + "\n" + NOTES)
    print("\nwrote results/normal_program.md")


if __name__ == "__main__":
    main()
