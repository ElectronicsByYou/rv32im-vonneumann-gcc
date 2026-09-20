# Custom RV32IM Assembler

## What this is

A hand-written, two-pass assembler in C that translates `.s` RISC-V assembly source
files into Logisim Evolution's `v2.0 raw` hex format. Built independently of GCC's own
assembler — used to hand-craft small, isolated test programs for validating individual
instructions or specific hardware mechanisms, without going through the full C
compilation pipeline (see `gcc_pipeline/README.md` for the GCC-based path).

## Source layout

```
src/lexer.c     Tokenizes each line of the .s file
src/symbols.c   First pass: builds a table of label -> address
src/encoder.c   Second pass: encodes each instruction into a 32-bit word
src/output.c    Writes the "v2.0 raw" hex file
src/main.c      Orchestrates lexer -> symbols -> encoder -> output
```

## Building

```bash
make
```
Produces an `assembler` executable.

## Usage

```bash
./assembler input.s output.txt
```

`output.txt` is ready to load directly into the Logisim RAM component
(right-click -> "Load Image...").

## Supported syntax

### Registers

**Numeric form only** — `x0` through `x31`. ABI names (`sp`, `ra`, `a0`, `t0`, etc.)
are **not** recognized.

```asm
addi x1, x0, 5      # correct
addi sp, x0, 5      # ERROR: not supported
```

### Instructions

```
Type R  : add sub and or xor sll srl sra slt sltu mul
Type I  : addi andi ori xori slli srli srai slti sltiu
Load    : lb lh lw lbu lhu
Store   : sb sh sw
Branch  : beq bne blt bge bltu bgeu
Jump    : jal jalr
Upper   : lui auipc
CSR     : csrrw csrrs csrrc csrrwi csrrsi csrrci
Special : mret
```

`FENCE`, `ECALL`, `EBREAK`, and the DIV/REM family are not implemented (matching what
the hardware itself supports).

### Immediates

Decimal by default; use a `0x` prefix for hexadecimal.

```asm
addi x1, x0, 11        # decimal eleven
addi x1, x0, 0x0B       # hexadecimal eleven (same value, different notation)
```

**Watch out for `ADDI`'s sign extension**: its 12-bit immediate is sign-extended, so
any value with bit 11 set (`0x800` and above, up to `0xFFF`) will be interpreted as
negative. Use `SLLI` to build such values instead (e.g. `addi x1,x0,1` then
`slli x1,x1,11` to get `0x800` safely), or compensate the upper 20 bits when using
`LUI`+`ADDI` for a full 32-bit constant whose low 12 bits have bit 11 set.

### Labels and branches/jumps

```asm
loop:
    addi x1, x1, 1
    jal  x0, loop        # label resolved automatically to a relative offset
```

Labels can only be used as branch/jump targets — **not** as a general-purpose
numeric immediate for other instructions (e.g. `addi x1, x0, my_label` does not work;
compute the address manually if needed for something like `csrrw x0, mtvec, x1`).

### CSR names

Recognized symbolic names (resolved to their real 12-bit address):

```
mstatus  -> 0x300
mie      -> 0x304
mtvec    -> 0x305
mepc     -> 0x341
mcause   -> 0x342
mip      -> 0x344
```

A raw numeric CSR address also works if a name isn't recognized:
```asm
csrrw x0, 0x300, x1     # equivalent to csrrw x0, mstatus, x1
```

### Load/Store addressing

Standard `imm(rs1)` syntax:
```asm
lw   x5, 0(x1)
sw   x2, 4(x1)
```

### Comments

`#` to end of line.

### Program termination

There is no implicit halt — end every program with an infinite loop so the CPU
doesn't run off into uninitialized memory:
```asm
end:
    jal x0, end
```

## Output format

```
v2.0 raw
<hex word 1>
<hex word 2>
...
```
One 32-bit instruction per line, in program order, starting at address `0x00000000`.
