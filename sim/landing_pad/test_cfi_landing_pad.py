import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge

CAUSE_NONE, CAUSE_NOT_LPAD, CAUSE_MISALIGN, CAUSE_LABEL = 0, 1, 2, 3
NOP = 0x00000013          # addi x0, x0, 0 (not an lpad)
X7_LABEL = 0x12345        # expected label the caller put in x7[31:12]

def lpad(label):
    # lpad = auipc x0, label  ->  label in [31:12], rd = 0, opcode 0010111
    return (label << 12) | 0b0010111

async def start(dut, enable=1):
    dut.cfi_enable.value = enable
    cocotb.start_soon(Clock(dut.clk, 10, "ns").start())
    dut.indirect_jump.value = 0
    dut.fetch_valid.value = 0
    dut.fetch_insn.value = 0
    dut.fetch_pc.value = 0
    dut.x7_label.value = X7_LABEL
    dut.resetn.value = 1
    await RisingEdge(dut.clk)
    dut.resetn.value = 0
    await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)
    dut.resetn.value = 1
    await FallingEdge(dut.clk)

async def jump(dut):
    dut.indirect_jump.value = 1
    await FallingEdge(dut.clk)
    dut.indirect_jump.value = 0

async def fetch(dut, insn, pc):
    dut.fetch_valid.value = 1
    dut.fetch_insn.value = insn
    dut.fetch_pc.value = pc
    await FallingEdge(dut.clk)
    dut.fetch_valid.value = 0
    return int(dut.fault.value), int(dut.fault_cause.value)

@cocotb.test()
async def test_jump_to_lpad_wildcard(dut):
    await start(dut)
    await jump(dut)
    assert await fetch(dut, lpad(0), 0x100) == (0, CAUSE_NONE)

@cocotb.test()
async def test_jump_to_lpad_matching_label(dut):
    await start(dut)
    await jump(dut)
    assert await fetch(dut, lpad(X7_LABEL), 0x100) == (0, CAUSE_NONE)

@cocotb.test()
async def test_jump_to_non_lpad(dut):
    await start(dut)
    await jump(dut)
    assert await fetch(dut, NOP, 0x100) == (1, CAUSE_NOT_LPAD)

@cocotb.test()
async def test_auipc_with_rd_not_x0_is_not_lpad(dut):
    await start(dut)
    await jump(dut)
    auipc_x5 = lpad(0) | (5 << 7)       # auipc x5, 0 is a real auipc, not a pad
    assert await fetch(dut, auipc_x5, 0x100) == (1, CAUSE_NOT_LPAD)

@cocotb.test()
async def test_label_one_bit_off(dut):
    await start(dut)
    await jump(dut)
    assert await fetch(dut, lpad(X7_LABEL ^ 1), 0x100) == (1, CAUSE_LABEL)

@cocotb.test()
async def test_misaligned_lpad(dut):
    await start(dut)
    await jump(dut)
    assert await fetch(dut, lpad(0), 0x102) == (1, CAUSE_MISALIGN)

@cocotb.test()
async def test_no_jump_no_check(dut):
    # straight-line code: a fetch with no indirect jump before it is never checked
    await start(dut)
    assert await fetch(dut, NOP, 0x100) == (0, CAUSE_NONE)

@cocotb.test()
async def test_only_next_fetch_checked(dut):
    # after a good landing, ELP is cleared, so the following NOP is fine
    await start(dut)
    await jump(dut)
    assert await fetch(dut, lpad(0), 0x100) == (0, CAUSE_NONE)
    assert await fetch(dut, NOP, 0x104) == (0, CAUSE_NONE)

@cocotb.test()
async def test_cfi_disabled(dut):
    await start(dut, enable=0)
    await jump(dut)
    assert await fetch(dut, NOP, 0x100) == (0, CAUSE_NONE)
