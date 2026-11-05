"""Reference model of mini_alu: the "answer key".

This file NEVER talks to the circuit. It only knows the specification
(the table at the top of rtl/mini_alu.sv) and answers two kinds of questions:

  * "give me some input values"           -> CORNERS, random_value()
  * "what is the right answer for (op, a, b)?" -> expected()

It is written from the specification, NOT by copying the RTL. If it copied the
RTL, it would copy its bugs, and the tests would pass anyway.
"""
import random:

# ---------------------------------------------------------------------------
# 1. Width of the data path
# ---------------------------------------------------------------------------
WIDTH = 8                    # the ALU works on 8-bit values
MASK = (1 << WIDTH) - 1      # 0b11111111 = 0xFF: "WIDTH bits set to 1"
                             #   1 << 8      = 0b1_0000_0000 (256)
                             #   (1 << 8)-1  = 0b0_1111_1111 (255)


def to_signed(x):
    """Read an 8-bit value as a signed (two's complement) number.

    If bit 7 is set, the value is negative: 0xFF -> -1, 0x80 -> -128.
    """
    return x - (1 << WIDTH) if x >> (WIDTH - 1) else x


# ---------------------------------------------------------------------------
# 2. The operations
#
#    name  : (op code, formula)
#    - the op code is copied from the RTL (it is the interface: which code
#      selects which operation);
#    - the formula comes from the specification.
#    Python integers have unlimited size, so formulas are computed exactly;
#    expected() then keeps only the 8 low bits, like the hardware.
# ---------------------------------------------------------------------------
OPS = {
    "add": (0b000, lambda a, b a + b),
    "sub": (0b001, lambda a, b: a - b),
    "and": (0b010, lambda a, b: a & b),
    "or":  (0b011, lambda a, b: a | b),
    "xor": (0b100, lambda a, b: a ^ b),
    "slt": (0b101, lambda a, b: int(to_signed(a) < to_signed(b))),
    "sll": (0b110, lambda a, b: a << (b & 0b111)),
    "srl": (0b111, lambda a, b: a >> (b & 0b111)),
}


def expected(op, a, b):
    """The correct 8-bit result of operation `op` on inputs a and b.

    Examples:
        expected("add", 0xFF, 0x01) -> 0x00   (0x100 masked to 8 bits)
        expected("sub", 0x00, 0x01) -> 0xFF   (-1 masked to 8 bits)
        expected("slt", 0xFF, 0x01) -> 0x01   (-1 < 1 when signed)
    """
    formula = OPS[op][1]
    return formula(a, b) & MASK


# ---------------------------------------------------------------------------
# 3. Input values
# ---------------------------------------------------------------------------
# Corner values: the values most likely to break an ALU.
CORNERS = [
    0x00, 0x01, 0x02,        # zero and small numbers
    0x07, 0x08,              # shift amounts: 7 is the max, 8 has b[2:0] = 0
    0x7F,                    # largest positive signed value (+127)
    0x80, 0x81,              # most negative signed value (-128), and -127
    0xFE, 0xFF,              # -2 and -1
    0x55, 0xAA,              # alternating bits: every bit position active
]


def random_value():
    """A random 8-bit value, biased towards the interesting ones.

    A purely uniform draw would rarely hit 0 or 0xFF. Mixing several
    distributions makes them frequent, while keeping truly random values
    for the cases nobody thought of.
    """
    k = random.random()
    if k < 0.4:
        return random.getrandbits(WIDTH)                       # 40 %: uniform
    if k < 0.6:
        return random.choice(CORNERS)                          # 20 %: a corner
    if k < 0.8:
        return 1 << random.randrange(WIDTH)                    # 20 %: one bit set
    return (random.choice(CORNERS) + random.randint(-2, 2)) & MASK  # near a corner
