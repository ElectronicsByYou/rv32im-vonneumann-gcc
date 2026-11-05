"""Functional coverage plan of mini_alu.

"Functional coverage" answers the question: did my tests exercise every
situation I care about? We list those situations ("bins") here, and the test
calls sample() on every vector to tick the ones that occurred.
"""
from funcov import FunctionalCoverage
from mini_alu_model import OPS, MASK

# Every 8-bit value falls into exactly one of these classes.
CLASSES = ("zero", "one", "max_pos", "min_neg", "minus_one", "pos", "neg")


def classify(x):
    if x == 0x00:
        return "zero"
    if x == 0x01:
        return "one"
    if x == 0x7F:
        return "max_pos"
    if x == 0x80:
        return "min_neg"
    if x == 0xFF:
        return "minus_one"
    return "neg" if x >> 7 else "pos"


cov = FunctionalCoverage("mini_alu")

# 1. every operation, with every class of a, with every class of b  (8 x 7 x 7)
for op in OPS:
    for ca in CLASSES:
        for cb in CLASSES:
            cov.declare(f"{op}.a_{ca}.b_{cb}")
    # 2. every operation producing a zero and a non-zero result     (8 x 2)
    cov.declare(f"{op}.result_zero")
    cov.declare(f"{op}.result_nonzero")

# 3. shifts: by 0, by the maximum (7), and with b >= 8 (upper bits ignored)
for op in ("sll", "srl"):
    for case in ("shift_0", "shift_7", "b_ge_8"):
        cov.declare(f"{op}.{case}")

# 4. carry out of ADD, borrow in SUB, both outcomes of SLT
for case in ("add.carry", "add.no_carry", "sub.borrow", "sub.no_borrow",
             "slt.true", "slt.false"):
    cov.declare(case)


def sample(op, a, b, result):
    """Called by the test for every vector applied to the DUT."""
    cov.hit(f"{op}.a_{classify(a)}.b_{classify(b)}")
    cov.hit(f"{op}.result_zero" if result == 0 else f"{op}.result_nonzero")
    if op in ("sll", "srl"):
        if b & 7 == 0:
            cov.hit(f"{op}.shift_0")
        if b & 7 == 7:
            cov.hit(f"{op}.shift_7")
        if b >= 8:
            cov.hit(f"{op}.b_ge_8")
    if op == "add":
        cov.hit("add.carry" if a + b > MASK else "add.no_carry")
    if op == "sub":
        cov.hit("sub.borrow" if a < b else "sub.no_borrow")
    if op == "slt":
        cov.hit("slt.true" if result == 1 else "slt.false")
