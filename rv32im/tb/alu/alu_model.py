"""Modele de reference de l'ALU (rv32im/rtl/alu.sv).

Ecrit a partir de la specification RISC-V, independamment du RTL.
"""
import random

WIDTH = 32
M = (1 << WIDTH) - 1          # masque 32 bits : 0xFFFFFFFF


def s(x):
    """Interprete un entier 32 bits comme signe (complement a deux)."""
    return x - (1 << WIDTH) if x >> (WIDTH - 1) else x


# nom : (code alu_op, fonction de reference)
OPS = {
    "add":    (0b0000, lambda a, b: a + b),
    "sub":    (0b0001, lambda a, b: a - b),
    "and":    (0b0010, lambda a, b: a & b),
    "or":     (0b0011, lambda a, b: a | b),
    "xor":    (0b0100, lambda a, b: a ^ b),
    "sll":    (0b0101, lambda a, b: a << (b & 31)),
    "srl":    (0b0110, lambda a, b: a >> (b & 31)),
    "sra":    (0b0111, lambda a, b: s(a) >> (b & 31)),
    "slt":    (0b1000, lambda a, b: int(s(a) < s(b))),
    "sltu":   (0b1001, lambda a, b: int(a < b)),
    "passb":  (0b1010, lambda a, b: b),
    "mul":    (0b1011, lambda a, b: a * b),
    "mulh":   (0b1100, lambda a, b: (s(a) * s(b)) >> WIDTH),
    "mulhsu": (0b1101, lambda a, b: (s(a) * b) >> WIDTH),
    "mulhu":  (0b1110, lambda a, b: (a * b) >> WIDTH),
}


def expected(name, a, b):
    """Resultat attendu sur 32 bits pour l'operation `name`."""
    return OPS[name][1](a, b) & M


# Valeurs limites : zero, petits nombres, bornes signees/non signees,
# motifs alternes, et valeurs autour de 32 pour les decalages.
CORNERS = [
    0, 1, 2, 31, 32, 33,
    0x7FFFFFFF, 0x80000000, 0x80000001,
    0xFFFFFFFE, 0xFFFFFFFF,
    0x55555555, 0xAAAAAAAA,
]


def rand_val():
    """Tirage aleatoire biaise vers les valeurs qui cassent les ALU."""
    k = random.random()
    if k < 0.4:
        return random.getrandbits(WIDTH)                 # uniforme
    if k < 0.6:
        return random.choice(CORNERS)                    # valeur limite
    if k < 0.8:
        return 1 << random.randrange(WIDTH)              # un seul bit a 1
    return (random.choice(CORNERS) + random.randint(-2, 2)) & M   # voisin d'une limite