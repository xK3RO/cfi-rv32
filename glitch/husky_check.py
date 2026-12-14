# Run from ~/cfi-rv32:  ~/cw-venv/bin/python glitch/husky_check.py
# No-glitch check: Husky supplies a clean 12 MHz clock, resets the EVN,
# and reads the trigger and the three result pins. Every run must match.
import time
import chipwhisperer as cw

scope = cw.scope()
scope.default_setup(verbose=False)
scope.clock.clkgen_freq = 12e6      # same speed as the old internal oscillator
scope.io.hs2 = "clkgen"             # clean clock on HS2, no glitch module
scope.io.tio1 = "high_z"            # input: fault_out
scope.io.tio2 = "high_z"            # input: evil_out
scope.io.tio3 = "high_z"            # input: done_out
scope.trigger.triggers = "tio4"     # trig pin
scope.adc.samples = 1000
scope.adc.timeout = 0.5
time.sleep(0.2)
print("clock locked:", scope.clock.clkgen_locked)

def run_once(cfi_on):
    scope.io.pdic = "high" if cfi_on else "low"
    scope.io.nrst = "low"
    time.sleep(0.005)
    scope.arm()
    scope.io.nrst = "high"          # design starts ~5.5 ms later
    timed_out = scope.capture()     # True means the trigger never came
    time.sleep(0.005)
    t1, t2, t3, _ = scope.io.tio_states
    return {"trigger": not timed_out, "fault": t1, "evil": t2, "done": t3,
            "trig_cycles": scope.adc.trig_count / scope.clock.adc_mul}

for cfi_on in (True, False):
    counts = {}
    for _ in range(100):
        r = run_once(cfi_on)
        key = (r["trigger"], r["fault"], r["evil"], r["done"])
        counts[key] = counts.get(key, 0) + 1
    print("CFI", "on " if cfi_on else "off", "(trigger, fault, evil, done) -> count:", counts)
    print("   trigger was high for about", r["trig_cycles"], "target clock cycles")
