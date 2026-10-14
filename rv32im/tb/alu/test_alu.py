"""Tests cocotb de l'ALU : chaque operation est comparee au modele de reference."""
import cocotb
from cocotb.triggers import Timer

from alu_model import OPS, CORNERS, expected, rand_val
from alu_coverage import cov, sample

N_RANDOM = 5000        # vecteurs aleatoires par operation
MAX_LOG = 10           # nombre maximum d'erreurs detaillees dans le log


async def apply(dut, name, a, b):
    """Applique un vecteur et renvoie (result, zero) lus sur le DUT."""
    dut.a.value = a
    dut.b.value = b
    dut.alu_op.value = OPS[name][0]
    await Timer(1, "ns")
    result = int(dut.result.value)
    sample(name, a, b, result)                # couverture fonctionnelle
    return result, int(dut.zero.value)


async def hold_for_waveform(dut):
    """Avant d'echouer : garde le dernier vecteur 1 ns de plus, puis remet les
    entrees a 0, pour que ce vecteur ait une largeur visible dans le chronogramme."""
    await Timer(1, "ns")
    dut.a.value = 0
    dut.b.value = 0
    dut.alu_op.value = 0
    await Timer(1, "ns")


async def run_vectors(dut, name, vectors):
    """Verifie une liste de (a, b) pour une operation, compte les erreurs."""
    errors = 0
    for a, b in vectors:
        got, zero = await apply(dut, name, a, b)
        exp = expected(name, a, b)
        if got != exp or zero != int(exp == 0):
            errors += 1
            if errors <= MAX_LOG:
                dut._log.error(
                    f"{name} a={a:08x} b={b:08x} : result={got:08x} zero={zero}, "
                    f"attendu result={exp:08x} zero={int(exp == 0)}")
    if errors:
        await hold_for_waveform(dut)
    assert errors == 0, f"{name} : {errors} erreur(s) sur {len(vectors)} vecteurs"


@cocotb.test()
@cocotb.parametrize(op=list(OPS))
async def test_corners(dut, op):
    """Toutes les paires de valeurs limites."""
    await run_vectors(dut, op, [(a, b) for a in CORNERS for b in CORNERS])


@cocotb.test()
@cocotb.parametrize(op=list(OPS))
async def test_random(dut, op):
    """Vecteurs aleatoires biaises."""
    await run_vectors(dut, op, [(rand_val(), rand_val()) for _ in range(N_RANDOM)])


@cocotb.test()
async def test_directed(dut):
    """Cas de la spec RISC-V, resultats ecrits en dur (independants du modele)."""
    cases = [
        # op        a           b           result attendu
        ("add",    0xFFFFFFFF, 0x00000001, 0x00000000),   # debordement -> zero
        ("sub",    0x00000000, 0x00000001, 0xFFFFFFFF),   # 0 - 1 = -1
        ("sll",    0x00000001, 0x00000020, 0x00000001),   # decalage de 32 = decalage de 0
        ("srl",    0x80000000, 0x0000001F, 0x00000001),   # pas d'extension de signe
        ("sra",    0x80000000, 0x0000001F, 0xFFFFFFFF),   # extension de signe
        ("slt",    0xFFFFFFFF, 0x00000001, 0x00000001),   # -1 < 1 en signe
        ("sltu",   0xFFFFFFFF, 0x00000001, 0x00000000),   # 0xFFFFFFFF > 1 en non signe
        ("passb",  0x12345678, 0xDEADB000, 0xDEADB000),   # LUI : b passe tel quel
        ("mul",    0xFFFFFFFF, 0xFFFFFFFF, 0x00000001),   # (-1)*(-1) = 1, poids faibles
        ("mulh",   0xFFFFFFFF, 0xFFFFFFFF, 0x00000000),   # (-1)*(-1) = 1, poids forts
        ("mulhsu", 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF),   # (-1)*(2^32-1), poids forts
        ("mulhu",  0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFE),   # (2^32-1)^2, poids forts
        ("mulh",   0x80000000, 0x80000000, 0x40000000),   # (-2^31)^2 = 2^62
    ]
    for name, a, b, exp in cases:
        got, zero = await apply(dut, name, a, b)
        if got != exp or zero != int(exp == 0):
            await hold_for_waveform(dut)
        assert got == exp, f"{name} a={a:08x} b={b:08x} : {got:08x} au lieu de {exp:08x}"
        assert zero == int(exp == 0), f"{name} a={a:08x} b={b:08x} : flag zero faux"


@cocotb.test()
async def test_invalid_opcode(dut):
    """Le code 1111 n'est pas attribue : result = 0 et zero = 1."""
    dut.a.value = 0xDEADBEEF
    dut.b.value = 0x12345678
    dut.alu_op.value = 0b1111
    await Timer(1, "ns")
    assert int(dut.result.value) == 0
    assert int(dut.zero.value) == 1


@cocotb.test()
async def test_zz_functional_coverage(dut):
    """Bilan : toutes les situations du plan de couverture ont ete observees."""
    cov.report(dut._log)
    assert cov.percent == 100.0, f"{len(cov.missing())} situation(s) jamais observee(s)"