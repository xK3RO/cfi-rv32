import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge

CAUSE_NONE, CAUSE_MISMATCH, CAUSE_UNDERFLOW, CAUSE_OVERFLOW = 0, 1, 2, 3
DEPTH = 16

async def start(dut):
    dut.cfi_enable.value = 1
    cocotb.start_soon(Clock(dut.clk, 10, "ns").start())
    dut.push_valid.value = 0
    dut.push_addr.value = 0
    dut.pop_valid.value = 0
    dut.pop_addr.value = 0
    dut.resetn.value = 1
    await RisingEdge(dut.clk)
    dut.resetn.value = 0
    await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)
    dut.resetn.value = 1
    await FallingEdge(dut.clk)

async def push(dut, addr):
    dut.push_valid.value = 1
    dut.push_addr.value = addr
    await FallingEdge(dut.clk)
    dut.push_valid.value = 0
    return int(dut.fault.value), int(dut.fault_cause.value)

async def pop(dut, addr):
    dut.pop_valid.value = 1
    dut.pop_addr.value = addr
    await FallingEdge(dut.clk)
    dut.pop_valid.value = 0
    return int(dut.fault.value), int(dut.fault_cause.value)

@cocotb.test()
async def test_matching_returns(dut):
    await start(dut)
    addrs = [0x100, 0x234, 0xABC]
    for a in addrs:
        assert await push(dut, a) == (0, CAUSE_NONE)
    assert int(dut.count.value) == 3
    for a in reversed(addrs):
        assert await pop(dut, a) == (0, CAUSE_NONE)
    assert int(dut.count.value) == 0

@cocotb.test()
async def test_mismatch(dut):
    await start(dut)
    await push(dut, 0x100)
    assert await pop(dut, 0x666) == (1, CAUSE_MISMATCH)

@cocotb.test()
async def test_one_bit_change(dut):
    await start(dut)
    await push(dut, 0x100)
    assert await pop(dut, 0x100 ^ 0x4) == (1, CAUSE_MISMATCH)

@cocotb.test()
async def test_wrong_order(dut):
    await start(dut)
    await push(dut, 0x100)
    await push(dut, 0x200)
    assert await pop(dut, 0x100) == (1, CAUSE_MISMATCH)

@cocotb.test()
async def test_underflow(dut):
    await start(dut)
    assert await pop(dut, 0x100) == (1, CAUSE_UNDERFLOW)
    assert int(dut.count.value) == 0

@cocotb.test()
async def test_overflow(dut):
    await start(dut)
    for i in range(DEPTH):
        assert await push(dut, 0x1000 + 4 * i) == (0, CAUSE_NONE)
    assert int(dut.count.value) == DEPTH
    assert await push(dut, 0x99990000) == (1, CAUSE_OVERFLOW)
    assert int(dut.count.value) == DEPTH
    for i in reversed(range(DEPTH)):
        assert await pop(dut, 0x1000 + 4 * i) == (0, CAUSE_NONE)


@cocotb.test()
async def test_reset_clears_stack(dut):
    """After reset the stack must be empty, so old return addresses can't be reused."""
    await start(dut)
    for a in (0x100, 0x200, 0x300):
        await push(dut, a)
    assert int(dut.count.value) == 3
    # pulse reset (active low) like start() does
    dut.resetn.value = 0
    await RisingEdge(dut.clk)
    await RisingEdge(dut.clk)
    dut.resetn.value = 1
    await FallingEdge(dut.clk)
    assert int(dut.count.value) == 0
    # popping the old top must now be an underflow fault, not a match
    fault, cause = await pop(dut, 0x300)
    assert (fault, cause) == (1, CAUSE_UNDERFLOW)



@cocotb.test()
async def test_disabled_never_faults(dut):
    """With CFI off, a bad return goes through with no fault (the attack baseline)."""
    await start(dut)
    dut.cfi_enable.value = 0
    await push(dut, 0x100)
    fault, cause = await pop(dut, 0x999)
    assert fault == 0
