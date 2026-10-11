"""Plan de couverture fonctionnelle de l'ALU : les situations a observer."""
from funcov import FunctionalCoverage
from alu_model import OPS, M

SHIFTS = ("sll", "srl", "sra")

# Classes de valeurs d'un operande 32 bits
CLASSES = ("zero", "one", "max_pos", "min_neg", "minus_one", "pos", "neg")


def classify(x):
    if x == 0:
        return "zero"
    if x == 1:
        return "one"
    if x == 0x7FFFFFFF:
        return "max_pos"
    if x == 0x80000000:
        return "min_neg"
    if x == 0xFFFFFFFF:
        return "minus_one"
    return "neg" if x >> 31 else "pos"


cov = FunctionalCoverage("alu")

for op in OPS:
    # 1. chaque operation avec chaque combinaison de classes (a, b)
    for ca in CLASSES:
        for cb in CLASSES:
            cov.declare(f"{op}.a_{ca}.b_{cb}")
    # 2. chaque operation avec un resultat nul et non nul (flag zero)
    cov.declare(f"{op}.result_zero")
    cov.declare(f"{op}.result_nonzero")

# 3. decalages : quantites limites, et bits hauts de b ignores
for op in SHIFTS:
    for case in ("shamt_0", "shamt_31", "b_ge_32"):
        cov.declare(f"{op}.{case}")

# 4. retenue / emprunt
for case in ("add.carry", "add.no_carry", "sub.borrow", "sub.no_borrow"):
    cov.declare(case)


def sample(op, a, b, result):
    """A appeler pour chaque vecteur applique au DUT."""
    cov.hit(f"{op}.a_{classify(a)}.b_{classify(b)}")
    cov.hit(f"{op}.result_zero" if result == 0 else f"{op}.result_nonzero")
    if op in SHIFTS:
        if b & 31 == 0:
            cov.hit(f"{op}.shamt_0")
        if b & 31 == 31:
            cov.hit(f"{op}.shamt_31")
        if b >= 32:
            cov.hit(f"{op}.b_ge_32")
    if op == "add":
        cov.hit("add.carry" if a + b > M else "add.no_carry")
    if op == "sub":
        cov.hit("sub.borrow" if a < b else "sub.no_borrow")