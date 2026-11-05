"""cocotb tests of mini_alu: the "examiner".

This is the only file that talks to the circuit. For every test vector it:
  1. picks input values           (from mini_alu_model: CORNERS / random_value)
  2. drives them into the DUT      (dut.a.value = ...)
  3. lets the simulator compute    (await Timer(...))
  4. reads the DUT outputs         (dut.result.value)
  5. asks the model for the answer (expected(...))
  6. compares, and records functional coverage

`dut` is the circuit. Its attributes are the ports of the SystemVerilog module:
dut.a, dut.b, dut.op, dut.result, dut.zero.
"""
import cocotb
from cocotb.triggers import Timer

from mini_alu_model import OPS, CORNERS, expected, random_value
from mini_alu_coverage import cov, sample

N_RANDOM = 2000     # random vectors per operation
MAX_LOG = 10        # at most this many failing vectors printed per test


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
async def apply(dut, op, a, b):
    """Drive one vector into the DUT and return its outputs (result, zero)."""
    dut.a.value = a
    dut.b.value = b
    dut.op.value = OPS[op][0]          # the op code, taken from the model's table
    await Timer(1, "ns")               # hand over to the simulator for 1 ns
    result = int(dut.result.value)     # read the 8 output bits as an integer
    sample(op, a, b, result)           # functional coverage
    return result, int(dut.zero.value)


async def hold_for_waveform(dut):
    """Called only just before a test fails.

    A waveform file records changes only. Without this, the file would end at
    the instant the last vector was applied, and that vector would be a
    zero-width line at the right edge of GTKWave. We keep it 1 ns longer, then
    change the inputs, so it gets a visible width.
    """
    await Timer(1, "ns")
    dut.a.value = 0
    dut.b.value = 0
    dut.op.value = 0
    await Timer(1, "ns")


async def check_vectors(dut, op, vectors):
    """Apply a list of (a, b) pairs for one operation; fail if any is wrong."""
    errors = 0
    for a, b in vectors:
        got, zero = await apply(dut, op, a, b)
        exp = expected(op, a, b)
        exp_zero = int(exp == 0)
        if got != exp or zero != exp_zero:
            errors += 1
            if errors <= MAX_LOG:
                dut._log.error(
                    f"{op} a={a:02x} b={b:02x} : got result={got:02x} zero={zero}, "
                    f"expected result={exp:02x} zero={exp_zero}")
    if errors:
        await hold_for_waveform(dut)
    assert errors == 0, f"{op}: {errors} wrong result(s) out of {len(vectors)} vectors"


# ---------------------------------------------------------------------------
# Tests. Each function marked @cocotb.test() is one test.
# @cocotb.parametrize(op=...) turns one function into one test per operation,
# so a failure points directly at the faulty operation.
# ---------------------------------------------------------------------------
@cocotb.test()
@cocotb.parametrize(op=list(OPS))
async def test_corners(dut, op):
    """Every pair of corner values (12 x 12 = 144 vectors per operation)."""
    await check_vectors(dut, op, [(a, b) for a in CORNERS for b in CORNERS])


@cocotb.test()
@cocotb.parametrize(op=list(OPS))
async def test_random(dut, op):
    """Biased random vectors."""
    await check_vectors(dut, op, [(random_value(), random_value()) for _ in range(N_RANDOM)])


@cocotb.test()
async def test_directed(dut):
    """Cases from the specification, with the answer written by hand.

    These do not use expected(): if the model had the same misunderstanding
    as the RTL, the two would agree and the other tests would pass. These
    hand-written answers break that circle.
    """
    cases = [
        # op      a     b     expected result   why
        ("add",  0xFF, 0x01, 0x00),           # carry is dropped
        ("sub",  0x00, 0x01, 0xFF),           # 0 - 1 = -1
        ("and",  0xF0, 0x3C, 0x30),
        ("or",   0xF0, 0x0F, 0xFF),
        ("xor",  0xFF, 0xFF, 0x00),           # zero flag must be set
        ("slt",  0xFF, 0x01, 0x01),           # -1 < 1 (signed)
        ("slt",  0x01, 0xFF, 0x00),           # 1 < -1 is false
        ("slt",  0x80, 0x7F, 0x01),           # -128 < 127
        ("sll",  0x01, 0x07, 0x80),           # shift by the maximum
        ("sll",  0x01, 0x08, 0x01),           # b = 8 -> b[2:0] = 0 -> no shift
        ("srl",  0x80, 0x07, 0x01),           # zeros shifted in
    ]
    for op, a, b, exp in cases:
        got, zero = await apply(dut, op, a, b)
        if got != exp or zero != int(exp == 0):
            await hold_for_waveform(dut)
        assert got == exp, f"{op} a={a:02x} b={b:02x}: got {got:02x}, expected {exp:02x}"
        assert zero == int(exp == 0), f"{op} a={a:02x} b={b:02x}: wrong zero flag"


@cocotb.test()
async def test_zz_functional_coverage(dut):
    """Must stay LAST: reports on everything the previous tests exercised."""
    cov.report(dut._log)
    assert cov.percent == 100.0, f"{len(cov.missing())} situation(s) never observed"
