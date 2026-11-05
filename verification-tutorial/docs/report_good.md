# Verification report: `mini_alu`

**Verdict: PASS** (18/18 tests passed)

## Context

| | |
|---|---|
| Date | 2026-10-15 18:28 |
| RTL file | `mini_alu.sv` |
| Design version (git) | `unknown` |
| Simulator | Verilator 5.048 |
| Test framework | cocotb 2.1.0 |
| Python | 3.13.16 |
| Random seed | `1792081692` |

To replay this exact simulation: `make COCOTB_RANDOM_SEED=1792081692`

## Summary

| Metric | Result |
|---|---|
| Tests passed | 18 / 18 |
| Tests failed | 0 |
| Simulated time | 17163 ns |
| Code coverage, lines | 9 / 10 (90.0 %) |
| Code coverage, toggle | 56 / 56 (100.0 %) |
| Functional coverage | 420 / 420 (100.0 %) |

## Test details

| Test | Status | Simulated time (ns) |
|---|---|---|
| `test_corners/op=add` | PASS | 144 |
| `test_corners/op=sub` | PASS | 144 |
| `test_corners/op=and` | PASS | 144 |
| `test_corners/op=or` | PASS | 144 |
| `test_corners/op=xor` | PASS | 144 |
| `test_corners/op=slt` | PASS | 144 |
| `test_corners/op=sll` | PASS | 144 |
| `test_corners/op=srl` | PASS | 144 |
| `test_random/op=add` | PASS | 2000 |
| `test_random/op=sub` | PASS | 2000 |
| `test_random/op=and` | PASS | 2000 |
| `test_random/op=or` | PASS | 2000 |
| `test_random/op=xor` | PASS | 2000 |
| `test_random/op=slt` | PASS | 2000 |
| `test_random/op=sll` | PASS | 2000 |
| `test_random/op=srl` | PASS | 2000 |
| `test_directed` | PASS | 11 |
| `test_zz_functional_coverage` | PASS | 0 |

## Coverage holes

- code: `mini_alu.sv:47 (lines) case`
