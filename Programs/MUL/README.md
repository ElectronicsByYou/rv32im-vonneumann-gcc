# MUL — Multiply (M extension)

## 1. What the instruction does (official RISC-V spec, RV32M)

```
MUL rd, rs1, rs2 : rd ← (rs1 × rs2)[31:0]
```
Multiplication between two registers, only the **low-order 32 bits** of the product are kept in `rd`. Since RISC-V arithmetic is modulo 2^32, this truncation produces the same bit pattern whether the operands are interpreted as signed or unsigned — no special handling is needed to support negative numbers on these low 32 bits.

## 2. Binary decomposition — Type R format

| Field | Bits | Value for MUL |
|---|---|---|
| opcode | `[6:0]` | `0110011` (0x33, same as base Type R) |
| rd | `[11:7]` | destination register |
| funct3 | `[14:12]` | `000` |
| rs1 | `[19:15]` | source register 1 |
| rs2 | `[24:20]` | source register 2 |
| funct7 | `[31:25]` | `0000001` (distinguishes the M extension from base Type R) |

**isMUL = `AND(isTypeR, funct7[0])`** — bit `IR[25]` (the low bit of `funct7`) alone is enough to detect the M extension, since no base RV32I instruction ever sets this bit.

## 3. Tested assembly code

```asm
addi x1, x0, 12        # x1 = 12
addi x2, x0, 8          # x2 = 8
mul  x3, x1, x2          # x3 = 12*8 = 96

addi x4, x0, -5           # x4 = -5
addi x5, x0, 7             # x5 = 7
mul  x6, x4, x5             # x6 = -5*7 = -35

addi x7, x0, -6            # x7 = -6
addi x8, x0, -3             # x8 = -3
mul  x9, x7, x8              # x9 = -6*-3 = 18

addi x10, x0, 0               # x10 = 0
addi x11, x0, 999               # x11 = 999
mul  x12, x10, x11               # x12 = 0
```

**Verified encoding (MUL instruction):**
```
0x0008 : 022081B3  (mul x3, x1, x2)
opcode=0110011, funct3=000, funct7=0000001
```

## 4. Instruction-specific control signals

| Signal | Equation | Value |
|---|---|---|
| `ALUSrc` | `OR(isTypeI, isLoad, isStore, isJALR, isAUIPC)` | 0 (uses SB, not ImmExt) |
| `ALUop` | final mux, `isMUL` priority | `1010` (MUL), takes priority over the ROM output |
| `ALUoutWrite` | `isState2` | 1 |
| `WBSrc` | `000` | ALUout |
| `RegWrite` | `AND(isState4, isTypeR)` | 1 |
| `RESET_CTR` | `AND(isState4, isTypeR)` | 1 |

## 5. Full program — state by state

**Instructions 1-2: `addi x1,x0,12` / `addi x2,x0,8`** — operand setup (already validated)

**Instruction 3: `mul x3, x1, x2`** — basic multiplication
```
State 0 — Fetch     : IR ← 0x022081B3, PC ← 12, PC_old ← 8
State 1 — Decode    : SA = X1 = 12, SB = X2 = 8
State 2 — Execute   : ALUout ← SA×SB = 12×8 = 96 (ALUSrc=0, isMUL=1 → ALUop=1010=MUL)
State 3 — Memory    : nothing (traversed empty)
State 4 — Writeback : X3 ← 96, RegWrite=1, RESET_CTR=1 → back to State 0
```

**Instructions 4-5: `addi x4,x0,-5` / `addi x5,x0,7`** — operand setup (negative × positive case)

**Instruction 6: `mul x6, x4, x5`** — multiplication with one negative operand
```
State 0 — Fetch     : IR ← 0x02520333, PC ← 24, PC_old ← 20
State 1 — Decode    : SA = X4 = -5 (0xFFFFFFFB), SB = X5 = 7
State 2 — Execute   : ALUout ← SA×SB = -5×7 = -35 (0xFFFFFFDD) (ALUop=1010=MUL)
State 3 — Memory    : nothing (traversed empty)
State 4 — Writeback : X6 ← 0xFFFFFFDD (-35), RegWrite=1, RESET_CTR=1 → back to State 0
```

**Instructions 7-8: `addi x7,x0,-6` / `addi x8,x0,-3`** — operand setup (two negatives)

**Instruction 9: `mul x9, x7, x8`** — multiplication of two negatives (positive result)
```
State 0 — Fetch     : IR ← 0x028384B3, PC ← 36, PC_old ← 32
State 1 — Decode    : SA = X7 = -6 (0xFFFFFFFA), SB = X8 = -3 (0xFFFFFFFD)
State 2 — Execute   : ALUout ← SA×SB = -6×-3 = 18 (ALUop=1010=MUL)
State 3 — Memory    : nothing (traversed empty)
State 4 — Writeback : X9 ← 18, RegWrite=1, RESET_CTR=1 → back to State 0
```

**Instructions 10-11: `addi x10,x0,0` / `addi x11,x0,999`** — operand setup (zero case)

**Instruction 12: `mul x12, x10, x11`** — multiplication by zero
```
State 0 — Fetch     : IR ← 0x02B50633, PC ← 48, PC_old ← 44
State 1 — Decode    : SA = X10 = 0, SB = X11 = 999
State 2 — Execute   : ALUout ← SA×SB = 0×999 = 0 (ALUop=1010=MUL)
State 3 — Memory    : nothing (traversed empty)
State 4 — Writeback : X12 ← 0, RegWrite=1, RESET_CTR=1 → back to State 0
```

60 clock ticks total (5 per instruction × 12).

## 6. Test result

✅ **Passed**:
```
X3  = 96   (12 × 8)
X6  = -35  (-5 × 7, one negative)
X9  = 18   (-6 × -3, two negatives)
X12 = 0    (0 × 999, boundary case)
```

This test confirms that the `isMUL` priority mechanism in the final `ALUop` mux works correctly (takes priority over the ROM output despite `isTypeR=1`), and that the `Multiplier` component natively handles signed arithmetic on the low 32 bits, with no extra processing required.

---

## Cumulative summary

✅ **38/47 RV32IM instructions validated.**

Deliberately left unimplemented: MULH/MULHSU/MULHU, DIV/DIVU/REM/REMU (partial M extension), and the Zicsr/CSR/MRET instructions (interrupts, deferred since the start of the project).
