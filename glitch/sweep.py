# Run from ~/cfi-rv32:  ~/cw-venv/bin/python glitch/sweep.py
# First clock-glitch sweep on the EVN, CFI ON. Logs every attempt to a CSV.
import csv, time, datetime, os
import chipwhisperer as cw

TRIES = 3                                # per setting, for this first pass
EXT_OFFSETS = range(0, 13)               # cycles after trigger
WIDTHS_PCT = range(2, 22, 2)             # 2..20 % of a clock period
OFFSETS_PCT = range(-20, 24, 4)          # -20..+20 %

scope = cw.scope()
scope.default_setup(verbose=False)
scope.clock.clkgen_freq = 12e6
scope.io.tio1 = "high_z"; scope.io.tio2 = "high_z"; scope.io.tio3 = "high_z"
scope.trigger.triggers = "tio4"
scope.adc.samples = 1000
scope.adc.timeout = 0.5
scope.glitch.enabled = True
scope.glitch.clk_src = "pll"
scope.glitch.output = "clock_xor"
scope.glitch.trigger_src = "ext_single"
scope.glitch.repeat = 1
scope.io.hs2 = "glitch"
time.sleep(0.2)
pss = scope.glitch.phase_shift_steps
print("clock locked:", scope.clock.clkgen_locked, " glitch locked:", scope.glitch.mmcm_locked,
      " phase steps per period:", pss)

def run_once(cfi_on=True):
    scope.io.pdic = "high" if cfi_on else "low"
    scope.io.nrst = "low"
    time.sleep(0.005)
    scope.arm()
    scope.io.nrst = "high"
    timed_out = scope.capture()
    time.sleep(0.005)
    fault, evil, done, _ = scope.io.tio_states
    if timed_out:              result = "no_trigger"
    elif evil and not fault:   result = "SUCCESS"      # attacker code ran, CFI did not fire
    elif fault and not evil:   result = "caught"       # normal: CFI caught it
    elif fault and evil:       result = "odd"          # both: look at these by hand
    elif done:                 result = "done_no_evil" # finished without the attack
    else:                      result = "crash"        # trap or hang without a CFI fault
    return result, fault, evil, done

def health_check():
    # one run with a clean clock: must still be "caught", or RAM may be corrupted
    scope.io.hs2 = "clkgen"
    r = run_once()[0]
    scope.io.hs2 = "glitch"
    return r == "caught"

name = os.path.join(os.path.dirname(os.path.abspath(__file__)), "results_" + datetime.datetime.now().strftime("%Y%m%d_%H%M") + ".csv")
with open(name, "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(["time", "cfi", "ext_offset", "width_pct", "offset_pct",
                "width_steps", "offset_steps", "try", "result", "fault", "evil", "done"])
    counts = {}
    for ext in EXT_OFFSETS:
        scope.glitch.ext_offset = ext
        for wp in WIDTHS_PCT:
            ws = round(wp / 100 * pss)
            scope.glitch.width = ws
            for op in OFFSETS_PCT:
                os_ = round(op / 100 * pss)
                scope.glitch.offset = os_
                for t in range(TRIES):
                    res, fa, ev, do = run_once()
                    counts[res] = counts.get(res, 0) + 1
                    w.writerow([time.time(), 1, ext, wp, op, ws, os_, t, res, fa, ev, do])
                    if res == "SUCCESS":
                        print("SUCCESS at ext_offset", ext, "width", wp, "% offset", op, "%")
                    if res not in ("caught", "SUCCESS") and not health_check():
                        print("Health check failed after", (ext, wp, op),
                              "- reflash with iceprog top_on.bin and restart from here.")
                        raise SystemExit
        f.flush()
        print("ext_offset", ext, "done:", counts)
print("Saved", name, "totals:", counts)
