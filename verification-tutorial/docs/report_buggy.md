# Verification report: `mini_alu`

**Verdict: FAIL** (15/18 tests passed)

## Context

| | |
|---|---|
| Date | 2026-10-15 18:28 |
| RTL file | `mini_alu_buggy.sv` |
| Design version (git) | `unknown` |
| Simulator | Verilator 5.048 |
| Test framework | cocotb 2.1.0 |
| Python | 3.13.16 |
| Random seed | `1792081709` |

To replay this exact simulation: `make COCOTB_RANDOM_SEED=1792081709`

## Summary

| Metric | Result |
|---|---|
| Tests passed | 15 / 18 |
| Tests failed | 3 |
| Simulated time | 17164 ns |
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
| `test_corners/op=slt` | FAIL | 146 |
| `test_corners/op=sll` | PASS | 144 |
| `test_corners/op=srl` | PASS | 144 |
| `test_random/op=add` | PASS | 2000 |
| `test_random/op=sub` | PASS | 2000 |
| `test_random/op=and` | PASS | 2000 |
| `test_random/op=or` | PASS | 2000 |
| `test_random/op=xor` | PASS | 2000 |
| `test_random/op=slt` | FAIL | 2002 |
| `test_random/op=sll` | PASS | 2000 |
| `test_random/op=srl` | PASS | 2000 |
| `test_directed` | FAIL | 8 |
| `test_zz_functional_coverage` | PASS | 0 |

## Failures

- `test_corners/op=slt`: slt: 70 wrong result(s) out of 144 vectors
- `test_random/op=slt`: slt: 959 wrong result(s) out of 2000 vectors
- `test_directed`: slt a=ff b=01: got 00, expected 01

## Coverage holes

- code: `mini_alu_buggy.sv:53 (lines) case`
