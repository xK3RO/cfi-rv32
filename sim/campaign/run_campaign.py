#!/usr/bin/env python3
"""Simulated fault campaign: standard CFI vs hardened CFI. SIMULATION ONLY.

This does not model a real clock glitch. It asks a simpler question: if ONE
signal is wrong for a moment, does the attack still get caught?

Each run starts from reset, runs one attack program with CFI on, and puts in
one fault, 0 to 12 clock cycles after the trigger pin goes high (the attacked
jump happens inside that window). Two kinds of fault:
  flip    one bit of a register is inverted once; the design may overwrite it
  force   a one-bit wire is held at 0 or at 1 for 1 or 2 clock cycles

Outcome of each run (same names as glitch/sweep.py):
  bypass        attacker code ran, CFI reported nothing
  odd           attacker code ran, although CFI reported a fault
  caught        CFI reported a fault, the core trapped, attacker code never ran
  done_no_evil  the program finished without running the attacker code
  crash         none of the above (trap or hang without a CFI report)
The attack succeeded in "bypass" and "odd".

As on the EVN board, memory stops answering once the core has trapped.

Simulation also has "unknown" values (X), which real hardware does not have,
and comparing with X can hide a mismatch. So in this campaign the core's
don't-care values are 0 and the shadow stack memories start at 0, in both
versions, and a run is rejected if X still reaches a return check.

usage: python3 run_campaign.py       (needs iverilog, and sim/attack/build/*.hex)
       python3 run_campaign.py --two-faults      two faults in every run

With --two-faults, every run gets two faults on two different signals, each with
its own start cycle. There are far too many pairs to try all of them, so PAIRS
random pairs are drawn (fixed seed, so the same pairs every time). Every signal
is equally likely, however many bits it has. Results go to two_faults.md.
"""
import csv, math, os, random, re, subprocess, sys
from collections import Counter
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
BUILD = os.path.join(HERE, "build")
OUT = os.path.join(ROOT, "results", "sim_faults")
STANDARD = "d08ba76"     # last commit before any hardening
PROGRAMS = {"attack": "return address", "fptr": "function pointer"}
OFFSETS = range(0, 13)   # cycles after the trigger
PAIRS = 20000            # two-fault runs per attack and per row of the table
OUTCOMES = ["bypass", "odd", "caught", "done_no_evil", "crash"]

# ---- fault list: (group, name, path in the design, bits) -------------------
# Groups "cfi", "core" and "fetch" are exactly the same list for both versions.
FLIP_BOTH = [
    ("cfi", "first check: fault",      "cpu.cfi_ss.fault", 1),
    ("cfi", "first check: count",      "cpu.cfi_ss.count", 5),
    ("cfi", "first check: ram_q",      "cpu.cfi_ss.ram_q", 32),
    ("cfi", "first check: last_push",  "cpu.cfi_ss.last_push", 32),
    ("cfi", "first check: pushed",     "cpu.cfi_ss.pushed", 1),
    ("cfi", "landing pad: elp",        "cpu.cfi_lp.elp", 1),
    ("cfi", "landing pad: fault",      "cpu.cfi_lp.fault", 1),
    ("cfi", "landing pad: x7 label",   "cpu.cfi_x7_label", 20),
    ("core", "cpu_state",      "cpu.cpu_state", 8),
    ("core", "latched_branch", "cpu.latched_branch", 1),
    ("core", "latched_store",  "cpu.latched_store", 1),
    ("core", "latched_stalu",  "cpu.latched_stalu", 1),
    ("core", "instr_jalr",     "cpu.instr_jalr", 1),
    ("core", "decoded_rd",     "cpu.decoded_rd", 5),
    ("core", "decoded_rs1",    "cpu.decoded_rs1", 5),
    ("core", "reg_pc",         "cpu.reg_pc", 32),
    ("core", "reg_next_pc",    "cpu.reg_next_pc", 32),
    ("core", "reg_out",        "cpu.reg_out", 32),
    ("core", "alu_out_q",      "cpu.alu_out_q", 32),
    # what the second landing pad check reads (it was added with step 4)
    ("fetch", "decoder_trigger", "cpu.decoder_trigger", 1),
    ("fetch", "instr_auipc",     "cpu.instr_auipc", 1),
    ("fetch", "mem_rdata_q",     "cpu.mem_rdata_q", 32),
]
FORCE_BOTH = [
    ("cfi", "push",                       "cpu.cfi_push"),
    ("cfi", "is_ret",                     "cpu.cfi_is_ret"),
    ("cfi", "pop",                        "cpu.cfi_pop"),
    ("cfi", "first check: fault wire",    "cpu.cfi_ss_fault"),
    ("cfi", "landing pad: jump",          "cpu.cfi_lp_jump"),
    ("cfi", "landing pad: fetch",         "cpu.cfi_lp_fetch"),
    ("cfi", "landing pad: fault wire",    "cpu.cfi_lp_fault"),
    ("cfi", "combined cfi_fault wire",    "cpu.cfi_fault"),
]
# Group "switch": the stored CFI on/off switch and its wire. Not the same
# list, because the hardened version stores it in more bits.
# Group "added": parts that only exist in the hardened version.
VERSIONS = {
    "standard": {
        "flip":  FLIP_BOTH + [("switch", "stored enable", "enable_ff", 1)],
        "force": FORCE_BOTH + [("switch", "enable wire", "cpu.cfi_enable")],
        "reported": "cfi_fault",
        "stacks": ["cpu.cfi_ss.stack_mem"],
        "compared": "cpu.cfi_pop && ^{cpu.cfi_ss.top_value, cpu.cfi_target}",
    },
    "hardened": {
        "flip": FLIP_BOTH + [
            ("switch", "stored enable A", "cpu.cfi_en.code", 8),
            ("switch", "stored enable B", "cpu.cfi_en_b.code", 8),
            ("added", "second check: fault",     "cpu.cfi_ss2.fault", 1),
            ("added", "second check: count",     "cpu.cfi_ss2.count", 5),
            ("added", "second check: top_inv",   "cpu.cfi_ss2.top_inv", 32),
            ("added", "second check: ret_q",     "cpu.cfi_ss2.ret_q", 1),
            ("added", "second check: check_now", "cpu.cfi_ss2.check_now", 1),
            ("added", "second decode: is_ret",      "cpu.cfi_dec2.is_ret", 1),
            ("added", "second decode: is_indirect", "cpu.cfi_dec2.is_indirect", 1),
            ("added", "second landing check: armed_n",   "cpu.cfi_lp2.armed_n", 1),
            ("added", "second landing check: fault",     "cpu.cfi_lp2.fault", 1),
            ("added", "second landing check: label_inv", "cpu.cfi_lp2.label_inv", 20),
            ("added", "lock_a", "cpu.cfi_lock.lock_a", 1),
            ("added", "lock_b", "cpu.cfi_lock.lock_b", 1),
        ],
        "force": FORCE_BOTH + [
            ("switch", "enable wire A", "cpu.cfi_on"),
            ("switch", "enable wire B", "cpu.cfi_on_b"),
            ("added", "enable alarm",             "cpu.cfi_en_alarm"),
            ("added", "second check: jump",       "cpu.cfi_jump_now"),
            ("added", "second check: fault wire", "cpu.cfi_ss2_fault"),
            ("added", "second landing check: fault wire", "cpu.cfi_lp2_fault"),
            ("added", "locked wire",              "cpu.cfi_locked"),
            ("added", "trap request wire",        "cpu.cfi_trap_req"),
        ],
        "reported": "(cfi_fault | cpu.cfi_locked)",
        "stacks": ["cpu.cfi_ss.stack_mem", "cpu.cfi_ss2.stack_inv"],
        "compared": "(cpu.cfi_pop && ^{cpu.cfi_ss.top_value, cpu.cfi_target}) | (cpu.cfi_ss2.check_now && ^{cpu.cfi_ss2.top_inv, cpu.reg_pc})",
    },
}

TB = r"""
`timescale 1ns/1ps
// Generated by run_campaign.py. One run per fault, printed as one line each.
module tb_campaign;
    reg clk = 0, resetn = 0;
    always #5 clk = ~clk;

    // The two faults of this run, 5 numbers each: index, bit_no, kind, length, offset.
    // kind: 0 = none, 1 = flip, 2 = force to 0, 3 = force to 1
    integer fault [0:9];
    integer index, bit_no, kind, length, offset;    // the one being put in now
    task pick(input integer n);
        begin
            index = fault[5*n]; bit_no = fault[5*n+1]; kind = fault[5*n+2];
            length = fault[5*n+3]; offset = fault[5*n+4];
        end
    endtask

    // Stands in for the enable flip-flop of the EVN top (standard version).
    reg enable_ff = 1;
    wire mem_valid, mem_instr, trap, cfi_fault;
    reg  mem_ready = 0;
    wire [31:0] mem_addr, mem_wdata;
    wire [3:0]  mem_wstrb;
    reg  [31:0] mem_rdata = 0;
    picorv32_cfi #(.REGS_INIT_ZERO(1)) cpu (
        .clk(clk), .resetn(resetn), .trap(trap),
        .cfi_enable(enable_ff), .cfi_fault(cfi_fault),
        .mem_valid(mem_valid), .mem_instr(mem_instr), .mem_ready(mem_ready),
        .mem_addr(mem_addr), .mem_wdata(mem_wdata), .mem_wstrb(mem_wstrb), .mem_rdata(mem_rdata),
        .pcpi_wr(1'b0), .pcpi_rd(32'b0), .pcpi_wait(1'b0), .pcpi_ready(1'b0), .irq(32'b0)
    );

    reg [31:0] program_hex [0:1023];
    reg [31:0] memory [0:1023];
    reg [8*200-1:0] hexfile;
    reg trig = 0, evil = 0, done = 0, reported = 0, trapped = 0;
    integer since_trig = -1;        // clock edges since the trigger went high
    integer trap_at = -1;
    always @(posedge clk) begin
        mem_ready <= 0;
        if (since_trig >= 0) since_trig <= since_trig + 1;
        if (resetn && @REPORTED@ === 1'b1) reported <= 1;
        if (resetn && (@COMPARED@) === 1'bx) $display("UNKNOWN %0d %0d %0d %0d %0d + %0d %0d %0d %0d %0d",
            fault[0], fault[1], fault[2], fault[3], fault[4], fault[5], fault[6], fault[7], fault[8], fault[9]);
        if (resetn && trap && !trapped) begin trapped <= 1; trap_at <= since_trig; end
        if (resetn && mem_valid && !mem_ready && !trapped && !trap && !done) begin
            if (mem_addr < 32'h1000) begin
                mem_ready <= 1;
                mem_rdata <= memory[mem_addr[11:2]];
                if (mem_wstrb[0]) memory[mem_addr[11:2]][ 7: 0] <= mem_wdata[ 7: 0];
                if (mem_wstrb[1]) memory[mem_addr[11:2]][15: 8] <= mem_wdata[15: 8];
                if (mem_wstrb[2]) memory[mem_addr[11:2]][23:16] <= mem_wdata[23:16];
                if (mem_wstrb[3]) memory[mem_addr[11:2]][31:24] <= mem_wdata[31:24];
            end else if (mem_addr == 32'h1000_0000) begin
                mem_ready <= 1;
                if (mem_wstrb[0] && mem_wdata[7:0] == "X") evil <= 1;
            end else if (mem_addr == 32'h3000_0000) begin
                mem_ready <= 1;
                if (mem_wstrb[0]) trig <= mem_wdata[0];
                if (mem_wstrb[0] && mem_wdata[0] && since_trig < 0) since_trig <= 0;
            end else if (mem_addr == 32'h2000_0000) done <= 1;
        end
    end

    task flip;
        case (index)
@FLIPS@
        endcase
    endtask
    task force_on;
        case (index)
@FORCES@
        endcase
    endtask
    task force_off;
        case (index)
@RELEASES@
        endcase
    endtask

    integer i, n, last, wait_cycles, listfile, got;
    task run;
        begin
            resetn = 0; enable_ff = 1;
            for (i = 0; i < 1024; i = i + 1) memory[i] = program_hex[i];
            for (i = 0; i < 16; i = i + 1) begin
@STACKS@
            end
            repeat (12) @(negedge clk);
            trig = 0; evil = 0; done = 0; reported = 0; trapped = 0;
            since_trig = -1; trap_at = -1; wait_cycles = 0;
            resetn = 1;
            // Faults are put in on the falling edge, so the next rising edge is
            // the first one that sees them.
            last = 0;
            for (n = 0; n < 2; n = n + 1) begin
                pick(n);
                if (offset + length > last) last = offset + length;
            end
            while (since_trig < last && wait_cycles < 200) begin
                @(negedge clk) wait_cycles = wait_cycles + 1;
                for (n = 0; n < 2; n = n + 1) begin
                    pick(n);
                    if (kind >= 2 && since_trig == offset + length) force_off;
                    if (kind == 1 && since_trig == offset) flip;
                    if (kind >= 2 && since_trig == offset) force_on;
                end
            end
            wait_cycles = 0;
            while (!evil && !done && wait_cycles < 100) begin
                @(negedge clk) wait_cycles = wait_cycles + 1;
                if (trapped && wait_cycles < 97) wait_cycles = 97;  // nothing more can happen
            end
            for (n = 0; n < 10; n = n + 1) $write("%0d ", fault[n]);
            $display("RUN %0d %0d %0d %0d %0d", evil, reported, trapped, done, trap_at);
        end
    endtask

    task read_faults;
        for (n = 0; n < 10; n = n + 1) got = $fscanf(listfile, "%d", fault[n]);
    endtask

    initial begin
        if (!$value$plusargs("HEX=%s", hexfile)) $finish;
        $readmemh(hexfile, program_hex);
        if (!$value$plusargs("LIST=%s", hexfile)) $finish;
        listfile = $fopen(hexfile, "r");
        read_faults;
        while (got == 1) begin
            run;
            read_faults;
        end
        $finish;
    end
endmodule
"""


def sh(*args, **kw):
    return subprocess.run(args, check=True, capture_output=True, text=True, **kw).stdout


def rtl_files(version):
    """Copy the RTL to build/, with the core's don't-care values set to 0.

    Standard comes from git (always the same), hardened is what is in rtl/ now.
    """
    if version == "standard":
        names = sh("git", "ls-tree", "--name-only", f"{STANDARD}:rtl", cwd=ROOT).split()
        read = lambda n: sh("git", "show", f"{STANDARD}:rtl/{n}", cwd=ROOT)
    else:
        names = os.listdir(os.path.join(ROOT, "rtl"))
        read = lambda n: open(os.path.join(ROOT, "rtl", n)).read()
    folder = os.path.join(BUILD, f"{version}_rtl")
    os.makedirs(folder, exist_ok=True)
    files = []
    for n in sorted(n for n in names if n == "picorv32_cfi.v" or re.fullmatch(r"cfi_\w+\.v", n)):
        files.append(os.path.join(folder, n))
        with open(files[-1], "w") as f:
            f.write(re.sub(r"(=\s*)(\d*)'bx;", r"\1\2'b0;", read(n)))
    return files


def build(version):
    v = VERSIONS[version]
    flips, forces, releases = [], [], []
    for i, (_, _, path, bits) in enumerate(v["flip"]):
        target = path if bits == 1 else f"{path}[bit_no]"
        flips.append(f"            {i}: {target} = ~{target};")
    for i, (_, _, path) in enumerate(v["force"]):
        forces.append(f"            {i}: if (kind == 3) force {path} = 1'b1; else force {path} = 1'b0;")
        releases.append(f"            {i}: release {path};")
    stacks = "\n".join(f"                {s}[i] = 32'd0;" for s in v["stacks"])
    tb = (TB.replace("@REPORTED@", v["reported"]).replace("@COMPARED@", v["compared"]).replace("@STACKS@", stacks)
            .replace("@FLIPS@", "\n".join(flips))
            .replace("@FORCES@", "\n".join(forces)).replace("@RELEASES@", "\n".join(releases)))
    tb_file = os.path.join(BUILD, f"tb_{version}.v")
    with open(tb_file, "w") as f:
        f.write(tb)
    vvp = os.path.join(BUILD, f"{version}.vvp")
    sh("iverilog", "-o", vvp, "-s", "tb_campaign", tb_file, *rtl_files(version))
    return vvp


NONE = (0, 0, 0, 0, 0)       # no fault


def fault_list(version):
    v = VERSIONS[version]
    runs = [NONE]                                              # no fault, first
    for i, (_, _, _, bits) in enumerate(v["flip"]):
        runs += [(i, b, 1, 0, t) for b in range(bits) for t in OFFSETS]
    for i in range(len(v["force"])):
        runs += [(i, 0, kind, n, t) for kind in (2, 3) for n in (1, 2) for t in OFFSETS]
    return [run + NONE for run in runs + [NONE]]               # no fault, again at the end


def pair_list(version, same_list):
    """PAIRS random pairs of faults on two different signals.

    same_list = only signals that exist in both versions. Then both versions get
    exactly the same pairs.
    """
    v = VERSIONS[version]
    flips  = [i for i, f in enumerate(v["flip"])  if not same_list or f in FLIP_BOTH]
    forces = [i for i, f in enumerate(v["force"]) if not same_list or f in FORCE_BOTH]
    signals = [("flip", i) for i in flips] + [("force", i) for i in forces]
    rng = random.Random(1)
    def one(signal):
        how, i = signal
        if how == "flip":
            return (i, rng.randrange(v["flip"][i][3]), 1, 0, rng.choice(OFFSETS))
        return (i, 0, rng.choice((2, 3)), rng.choice((1, 2)), rng.choice(OFFSETS))
    pairs = [one(a) + one(b) for a, b in (rng.sample(signals, 2) for _ in range(PAIRS))]
    return [NONE + NONE] + pairs + [NONE + NONE]


def outcome(evil, reported, trapped, done):
    if evil:
        return "odd" if reported else "bypass"
    if reported and trapped:
        return "caught"
    return "done_no_evil" if done else "crash"


def simulate(version, program, vvp, runs, name):
    """Run a list of faults. Returns (the faults, evil, reported, trapped, done, trap_at) for each."""
    list_file = os.path.join(BUILD, f"{version}_{program}_{name}.txt")
    with open(list_file, "w") as f:
        f.writelines(" ".join(map(str, r)) + "\n" for r in runs)
    hexfile = os.path.join(ROOT, "sim", "attack", "build", f"{program}.hex")
    lines = sh("vvp", "-n", vvp, f"+HEX={hexfile}", f"+LIST={list_file}").splitlines()
    unknown = [l for l in lines if l.startswith("UNKNOWN")]
    assert not unknown, f"X reached a return check: {unknown[:5]}"
    out = [tuple(map(int, l.replace("RUN ", "").split())) for l in lines if "RUN " in l]
    assert [o[:10] for o in out] == runs, "the simulator did not run the whole list"
    clean = out[0]
    assert clean == out[-1], "the no-fault run changed: a fault leaked into the next run"
    assert outcome(*clean[10:14]) == "caught", "the attack is not caught without faults"
    print(f"{version:9} {program:7} {len(runs) - 2} {name}; no fault: trap {clean[14]} cycles after trigger")
    return out[1:-1]


def campaign(version, program, vvp):
    v, rows = VERSIONS[version], []
    for run in simulate(version, program, vvp, fault_list(version), "faults"):
        index, bit, kind, length, offset = run[:5]
        evil, reported, trapped, done, trap_at = run[10:]
        group, name = v["flip" if kind == 1 else "force"][index][:2]
        rows.append({"version": version, "program": program, "group": group, "signal": name,
                     "fault": ["", "flip", "force 0", "force 1"][kind], "bit": bit, "cycles": length,
                     "offset": offset, "outcome": outcome(evil, reported, trapped, done)})
    return rows


def table(rows):
    lines = ["| Attack | Signals | Version | Faults | " + " | ".join(OUTCOMES) + " | attack succeeded |",
             "|---|---|---|" + "---|" * (len(OUTCOMES) + 2)]
    labels = {"cfi": "CFI logic (same list)", "core": "Core registers (same list)",
              "fetch": "Fetch registers (same list)",
              "switch": "On/off switch", "added": "Added hardware"}
    for program, title in PROGRAMS.items():
        for group, label in labels.items():
            for version in VERSIONS:
                c = Counter(r["outcome"] for r in rows if (r["program"], r["group"], r["version"]) == (program, group, version))
                if c:
                    n = sum(c.values())
                    lines.append(f"| {title} | {label} | {version} | {n} | " + " | ".join(str(c[o]) for o in OUTCOMES)
                                 + f" | {c['bypass'] + c['odd']} |")
    return lines


def successes(rows):
    lines = ["| Attack | Version | Signal | Fault | Cycles held | Succeeds | Offsets (cycles after trigger) |", "|---|---|---|---|---|---|---|"]
    seen = {}
    for r in rows:
        if r["outcome"] in ("bypass", "odd"):
            key = (PROGRAMS[r["program"]], r["version"], r["signal"], r["fault"], r["cycles"] or "-")
            seen.setdefault(key, []).append(r["offset"])
    for key, offsets in seen.items():
        lines.append("| " + " | ".join(map(str, key)) + f" | {len(offsets)} | {', '.join(map(str, sorted(set(offsets))))} |")
    return lines


def interval(k, n):
    """95% confidence interval (Wilson) for k successes in n runs, in percent."""
    z, p = 1.96, k / n
    middle, half = p + z*z/(2*n), z * math.sqrt(p*(1-p)/n + z*z/(4*n*n))
    return f"{100*max(0, middle-half)/(1+z*z/n):.2f} to {100*(middle+half)/(1+z*z/n):.2f}%"


def two_faults(vvps):
    samples = [("standard", True), ("hardened", True), ("hardened", False)]
    jobs = [(program, version, same) for program in PROGRAMS for version, same in samples]
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        results = list(pool.map(lambda j: simulate(j[1], j[0], vvps[j[1]], pair_list(j[1], j[2]),
                                                   "pairs_same_list" if j[2] else "pairs_all"), jobs))
    lines = ["| Attack | Signals drawn from | Version | Pairs | attack succeeded | Rate | 95% interval |", "|---|---|---|---|---|---|---|"]
    pairs = Counter()
    for (program, version, same), out in zip(jobs, results):
        wins = [run for run in out if run[10]]              # attacker code ran
        lines.append(f"| {PROGRAMS[program]} | {'same list' if same else 'all hardened signals'} | {version} | {len(out)} | {len(wins)} | "
                     f"{100*len(wins)/len(out):.2f}% | {interval(len(wins), len(out))} |")
        if version == "hardened":
            for run in wins:
                both = sorted(VERSIONS[version]["flip" if f[2] == 1 else "force"][f[0]][1] + ["", " flip", " force 0", " force 1"][f[2]]
                              for f in (run[:5], run[5:10]))
                pairs[(PROGRAMS[program], *both)] += 1
    found = ["| Attack | First signal | Second signal | Successes |", "|---|---|---|---|"]
    found += ["| " + " | ".join(key) + f" | {n} |" for key, n in sorted(pairs.items(), key=lambda x: (x[0][0], -x[1], x[0]))]
    with open(os.path.join(OUT, "two_faults.md"), "w") as f:
        f.write("# Two simulated faults per run (simulation only, not hardware glitching)\n\n"
                f"Made by `sim/campaign/run_campaign.py --two-faults`. Standard = commit {STANDARD}. "
                "Hardened = `rtl/` at the commit that contains this file.\n\n"
                f"This is a random sample, not every pair: {PAIRS} pairs per row, fixed seed. \"Same list\" rows use exactly the "
                "same pairs on both versions, only on signals that both versions have. The other rows also draw from the "
                "hardware that hardening added. One fault is often enough on the standard version, so many of its pairs "
                "succeed because of only one of the two. The rates depend on how the pairs are drawn, so they are not the chance that a "
                "real glitch works.\n\n## Results\n\n" + "\n".join(lines) +
                "\n\n## Pairs that beat the hardened version (both hardened samples together)\n\n" + "\n".join(found) + "\n")
    print("\n".join(lines))
    print("wrote results/sim_faults/two_faults.md")


def main():
    os.makedirs(BUILD, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    vvps = {version: build(version) for version in VERSIONS}
    if "--two-faults" in sys.argv:
        return two_faults(vvps)
    jobs = [(version, program) for version in VERSIONS for program in PROGRAMS]
    with ThreadPoolExecutor(4) as pool:        # the four simulations run side by side
        results = pool.map(lambda j: campaign(*j, vvps[j[0]]), jobs)
    rows = [row for result in results for row in result]
    with open(os.path.join(OUT, "faults.csv"), "w", newline="") as f:
        w = csv.DictWriter(f, rows[0].keys(), lineterminator="\n")
        w.writeheader()
        w.writerows(rows)
    with open(os.path.join(OUT, "tables.md"), "w") as f:
        f.write("# Simulated fault campaign (simulation only, not hardware glitching)\n\n"
                f"Made by `sim/campaign/run_campaign.py`; the fault model is described at the top of that file. "
                f"Standard = commit {STANDARD}. Hardened = `rtl/` at the commit that contains this file.\n\n"
                "## Outcomes\n\n" + "\n".join(table(rows)) +
                "\n\nThe hardened version has more signals, so it gets more faults in total. Only the \"same list\" rows "
                "compare the two versions fault for fault.\n\n"
                "## Every fault that let the attack succeed\n\n" + "\n".join(successes(rows)) + "\n")
    print("\n".join(table(rows)))
    print("wrote results/sim_faults/faults.csv and tables.md")


if __name__ == "__main__":
    main()
