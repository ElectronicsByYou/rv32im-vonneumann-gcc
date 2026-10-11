# Rapport de verification : `alu`

**Verdict : CONFORME** (33/33 tests passes)

## Contexte

| | |
|---|---|
| Date | 2026-10-11 17:56 |
| Version du design (git) | `47b1be7 (+ modifications non commitees)` |
| Simulateur | Verilator 5.053 devel rev v5.052-346-gc57441178 (mod) |
| Framework de test | cocotb 2.1.0 |
| Python | 3.10.12 |
| Graine aleatoire | `1791734161` |

Pour rejouer cette simulation a l'identique : `make COCOTB_RANDOM_SEED=1791734161`

## Synthese

| Indicateur | Resultat |
|---|---|
| Tests passes | 33 / 33 |
| Tests en echec | 0 |
| Temps simule | 77549 ns |
| Couverture de code, basculements (toggle) | 1108 / 1108 (100.0 %) |
| Couverture de code, lignes | 17 / 17 (100.0 %) |
| Couverture fonctionnelle | 778 / 778 (100.0 %) |

## Detail des tests

| Test | Statut | Temps simule (ns) |
|---|---|---|
| `test_corners/op=add` | PASS | 169 |
| `test_corners/op=sub` | PASS | 168 |
| `test_corners/op=and` | PASS | 169 |
| `test_corners/op=or` | PASS | 169 |
| `test_corners/op=xor` | PASS | 169 |
| `test_corners/op=sll` | PASS | 169 |
| `test_corners/op=srl` | PASS | 169 |
| `test_corners/op=sra` | PASS | 169 |
| `test_corners/op=slt` | PASS | 169 |
| `test_corners/op=sltu` | PASS | 169 |
| `test_corners/op=passb` | PASS | 169 |
| `test_corners/op=mul` | PASS | 169 |
| `test_corners/op=mulh` | PASS | 169 |
| `test_corners/op=mulhsu` | PASS | 169 |
| `test_corners/op=mulhu` | PASS | 169 |
| `test_random/op=add` | PASS | 5000 |
| `test_random/op=sub` | PASS | 5000 |
| `test_random/op=and` | PASS | 5000 |
| `test_random/op=or` | PASS | 5000 |
| `test_random/op=xor` | PASS | 5000 |
| `test_random/op=sll` | PASS | 5000 |
| `test_random/op=srl` | PASS | 5000 |
| `test_random/op=sra` | PASS | 5000 |
| `test_random/op=slt` | PASS | 5000 |
| `test_random/op=sltu` | PASS | 5000 |
| `test_random/op=passb` | PASS | 5000 |
| `test_random/op=mul` | PASS | 5000 |
| `test_random/op=mulh` | PASS | 5000 |
| `test_random/op=mulhsu` | PASS | 5000 |
| `test_random/op=mulhu` | PASS | 5000 |
| `test_directed` | PASS | 13 |
| `test_invalid_opcode` | PASS | 1 |
| `test_zz_functional_coverage` | PASS | 0 |

## Trous de couverture

Aucun.
