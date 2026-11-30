# `alu`

32-bit arithmetic and logic unit of the RV32IM CPU: 10 base operations plus the 4 multiplication operations of the M extension.

## Role

Purely combinational block (no clock, no state). It computes the result of R-type and I-type instructions, the address of loads and stores, the comparison used by branches (through `zero` and `result[0]`) and the target of JALR.

- Operand A comes from `rs1` or from `PC_old` (AUIPC), operand B from `rs2` or from the immediate.
- `result` is registered in `ALUout` (or `MAR` for loads and stores) by the control unit.
- `zero` and `result[0]` go back to the control unit to decide branches.

## Ports

| Name | Dir | Width | Meaning |
|---|---|---|---|
| `a` | in | `WIDTH` | Operand A |
| `b` | in | `WIDTH` | Operand B (`b[4:0]` is the shift amount for shifts) |
| `alu_op` | in | 4 | Operation code (table below) |
| `result` | out | `WIDTH` | Result |
| `zero` | out | 1 | `1` when `result == 0` |

Parameter: `WIDTH` (default 32).

## Operations

| `alu_op` | Name | Result |
|---|---|---|
| `0000` | ADD | `a + b` |
| `0001` | SUB | `a - b` |
| `0010` | AND | `a & b` |
| `0011` | OR | `a \| b` |
| `0100` | XOR | `a ^ b` |
| `0101` | SLL | `a << b[4:0]` |
| `0110` | SRL | `a >> b[4:0]` (zeros enter on the left) |
| `0111` | SRA | `a >>> b[4:0]` (sign bit copied) |
| `1000` | SLT | `1` if `a < b` signed, else `0` |
| `1001` | SLTU | `1` if `a < b` unsigned, else `0` |
| `1010` | MUL | low 32 bits of `a * b` |
| `1011` | MULH | high 32 bits of signed × signed |
| `1100` | MULHSU | high 32 bits of signed (`a`) × unsigned (`b`) |
| `1101` | MULHU | high 32 bits of unsigned × unsigned |
| other | | `0` |

The numbering is the one of the Logisim ALU. LUI does not use the ALU: the immediate goes straight to the register file through the write-back mux.

Design notes:
- The shift amount is fixed to 5 bits (`b[4:0]`), correct for RV32.
- The three multipliers (signed × signed, signed × unsigned, unsigned × unsigned) are combinational. Their timing and DSP usage are to be measured at synthesis.

## Testbench

- File: [`tb/tb_alu.sv`](../../tb/tb_alu.sv), self-checking. It prints one `[ OK ]` or `[FAIL]` line per check and a final `ALL TESTS PASS` or `FAILURE` line.
- Expected values are written by hand from the definition of each operation, not recomputed with the same operators as the RTL.
- Checks (22):
  - ADD, including wraparound (`ffffffff + 1 = 0`)
  - SUB, including a negative result and a zero result
  - AND, OR, XOR on a pattern that covers the full truth table of each gate
  - SLL (with the upper bits of `b` ignored), SRL, SRA on negative and positive values
  - SLT and SLTU on the classic signed/unsigned pitfall
  - MUL, MULH (small and large negative operands), MULHU, MULHSU
  - the `zero` flag
- How to run (Vivado xsim): in the Tcl console, `source tools/run_xsim.tcl` then `run_tb tb_alu`. This sets `tb_alu` as the simulation top, runs it to the end and saves the log. No arguments are needed.

## Result

| Item | Value |
|---|---|
| Tool and version | Vivado xsim 2025.2 |
| Date | 2026-11-29 |
| Checks | 22 |
| Errors | 0 |
| Log | [`docs/sim_results/tb_alu.log`](../sim_results/tb_alu.log) |

## Synthesis notes

- Linter (Vivado RTL analysis): 2 warnings, `ASSIGN-6` on `prod_ss` and `prod_su` (`alu.sv`, lines 49-50). The low 32 bits of these two 64-bit products are never read, because MULH and MULHSU only use the high half. This is intentional and the unused bits are removed during synthesis. No errors.
- Timing and DSP usage of the three combinational multipliers: not measured yet (to be done with the top-level synthesis).