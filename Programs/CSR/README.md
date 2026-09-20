# CSR Instruction Test

Hand-assembled test (via the custom two-pass assembler) validating all 6 CSR instructions
(`CSRRW`, `CSRRS`, `CSRRC`, `CSRRWI`, `CSRRSI`, `CSRRCI`) against all 6 implemented CSR
registers (`mstatus`, `mie`, `mtvec`, `mepc`, `mcause`, `mip`).

## csr_full_test

Four phases:
1. `CSRRW` writes a distinct known value into each of the 5 writable registers.
2. `CSRRS`/`CSRRC` set/clear specific bits on `mstatus`.
3. `CSRRSI`/`CSRRCI` (run *before* `CSRRWI`, deliberately) prove that the set/clear
   immediate variants leave untouched bits alone, before `CSRRWI` demonstrates a full
   overwrite.
4. `CSRRW`/`CSRRS` attempt to write and then read `mip`, verifying it is hardware-driven
   and ignores software writes.

**Expected final state:**
```
mstatus = 0x00000015    mie     = 0x22222222
mtvec   = 0x33333333     mepc    = 0x44444444
mcause  = 0x55555555      mip     = 0x00000000
```
See register-level expectations (x11–x29) in the source comments.

## Bugs found and fixed via this test

1. `isMRET` conflated Type-R `funct7` with the upper bits of `csr_addr` (Type-I) —
   fixed by requiring `funct3==000` in addition to the `funct7==0x18` check.
2. `DataIn`'s register-variant source was wired to `SB` (`IR[24:20]`) instead of `SA`
   (`IR[19:15]`, the true `rs1` position for CSR instructions).
3. `DataOut` lacked a capture register — was returning the *new* value instead of the
   value read *before* the write.
4. That capture register's `EN` had to be gated by `write` (active only at State 2),
   not permanently enabled.
5. The `new_value` mux (CSRRW/CSRRS/CSRRC selection via `funct3[1:0]`) had its three
   entries shifted by one position.
