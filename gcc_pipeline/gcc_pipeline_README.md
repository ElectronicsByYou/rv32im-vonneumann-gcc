# GCC Pipeline — From C to Logisim-loadable hex

## What this is

A complete toolchain that compiles **real C code**, using the official
`riscv64-unknown-elf-gcc` cross-compiler, into a `v2.0 raw` hex file that can be loaded
directly into the RAM of the RV32IM CPU running in Logisim Evolution.

Unlike the hand-written assembler (see `assembler/README.md`), this pipeline runs
through the actual GCC compiler, its assembler, its linker, and (when needed) its
software floating-point / soft-division runtime library (`libgcc`). It is the path used
to validate that the CPU can run C programs a real toolchain produces — not just
hand-crafted test instructions.

## Required files

```
crt0.s        Startup assembly code, runs before main()
linker.ld     Memory layout script (where code/data/stack go)
bin2logisim.py  Converts the compiled binary to Logisim's "v2.0 raw" hex format
main.c        Your C program
```

### crt0.s

Runs first, at address `0x00000000`. Initializes the stack pointer, the global pointer,
zeroes the `.bss` section (uninitialized global variables), then calls `main()`.
If `main()` ever returns, it loops forever on `_halt` (there is no OS to hand control
back to).

```asm
.section .text.startup
.global _start
_start:
    lui  sp, %hi(_stack_top)
    addi sp, sp, %lo(_stack_top)
    andi sp, sp, -16
    lui  gp, %hi(_global_base)
    addi gp, gp, %lo(_global_base)

    lui  a0, %hi(_bss_start)
    addi a0, a0, %lo(_bss_start)
    lui  a1, %hi(_bss_end)
    addi a1, a1, %lo(_bss_end)
bss_loop:
    beq  a0, a1, bss_done
    sw   x0, 0(a0)
    addi a0, a0, 4
    jal  x0, bss_loop
bss_done:
    addi a0, x0, 0
    addi a1, x0, 0
    jal  ra, main
_halt:
    jal  x0, _halt
```

**Important**: do not add any CSR instruction here (e.g. disabling interrupts at boot)
unless the CSR file and its opcode decoding are already wired — the control unit will
not recognize an unimplemented CSR opcode and the CPU will hang before ever reaching
`main()`.

### linker.ld

Tells the linker where the CPU's RAM lives and how to lay out the program inside it.
Must match the real RAM size wired in Logisim (64KB here).

```ld
MEMORY {
    RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 64K
}

SECTIONS {
    .text : { *(.text.startup) *(.text) *(.rodata) } > RAM
    .data : { *(.data) } > RAM
    .bss  : { *(.bss) *(COMMON) } > RAM

    _stack_top   = ORIGIN(RAM) + LENGTH(RAM) - 4;
    _global_base = ADDR(.data);
    _bss_start   = ADDR(.bss);
    _bss_end     = ADDR(.bss) + SIZEOF(.bss);
}
```

### bin2logisim.py

Converts the flat binary produced by `objcopy` into Logisim's `v2.0 raw` text format
(one 32-bit little-endian hex word per line).

```python
#!/usr/bin/env python3
import sys

def main():
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} <input.bin> <output.txt>", file=sys.stderr)
        sys.exit(1)

    in_path, out_path = sys.argv[1], sys.argv[2]
    with open(in_path, "rb") as f:
        data = f.read()

    remainder = len(data) % 4
    if remainder != 0:
        data += b"\x00" * (4 - remainder)

    with open(out_path, "w") as f:
        f.write("v2.0 raw\n")
        for i in range(0, len(data), 4):
            word = int.from_bytes(data[i:i+4], byteorder="little")
            f.write(f"{word:08x}\n")

if __name__ == "__main__":
    main()
```

## Writing main.c — memory allocation rules

### Never hardcode a RAM address for a result/variable

The linker (via `linker.ld`) decides where each global variable actually lands in RAM.
Declaring a real global variable and letting the linker place it is the only safe way
to reserve space — a hand-picked address might overlap with the program's own code.

```c
volatile unsigned int result;   /* correct: linker places this safely in .bss */
```

To find the real address the linker chose, after compiling:
```bash
riscv64-unknown-elf-nm prog.elf | grep result
```

### Always use `volatile` for anything memory-mapped or externally observed

Without `volatile`, GCC's optimizer may reorder, merge, or delete accesses it thinks
are redundant — catastrophic for hardware registers, since each access is a real
side effect (lighting an LED, reading a button), not just data movement.

```c
volatile unsigned int result_storage;                  /* a plain RAM variable you want to inspect */
#define LED_COL(i) (*((volatile unsigned int*)(0x00010004 + (i)*4)))  /* MMIO */
```

### Known MMIO addresses on this CPU

```
0x00010000            buttons (read)
0x00010004 - 0x10028   LED matrix, 10 columns, 4 bytes apart (write-only, no read path!)
0x0001002C             free-running Counter (read)
0x00010030             TTY character output (write-only, 7-bit ASCII)
```

**LED registers are write-only.** Never use `LED_COL(i) |= x;` — this implicitly reads
the register first, which returns undefined data (there is no read path wired). Always
compute the full new value in software and assign it in one write:
`LED_COL(i) = value;`.

### Division/modulo

`-mno-div` (see below) forces GCC to route `/` and `%` on a **variable** divisor through
a software routine in `libgcc` — safe, since no hardware `DIV` instruction is emitted.

Division/modulo by a **compile-time constant** (e.g. `n % 10`, `x / 7`) is instead
optimized by GCC into a multiply-by-magic-constant sequence using `MULH`/`MULHU`
— this bypasses `-mno-div` entirely (no `DIV` instruction is ever generated for this
case), so it only works correctly if `MULH`/`MULHSU`/`MULHU` are implemented in hardware
(they are, on this CPU).

### Interrupt service routines

Use `__attribute__((interrupt))` — GCC automatically generates the register
save/restore prologue/epilogue and ends the function with `mret` instead of `ret`.

```c
void __attribute__((interrupt)) isr_handler(void) {
    /* handle the interrupt */
}
```

### CSR access

No compiler intrinsics exist for CSR instructions — use inline assembly. Requires
`_zicsr` appended to `-march` (see below), otherwise GCC's assembler rejects CSR
opcodes even though they are part of the base spec's control mechanism.

```c
asm volatile("csrw mtvec, %0" :: "r"(isr_addr));   /* pseudo-instr for csrrw x0,mtvec,rs1 */
asm volatile("csrs mie, %0"   :: "r"(mie_val));      /* pseudo-instr for csrrs x0,mie,rs1 */
unsigned int cause;
asm volatile("csrr %0, mcause" : "=r"(cause));         /* pseudo-instr for csrrs rd,mcause,x0 */
```

## Step-by-step commands

### 1. Compile

```bash
riscv64-unknown-elf-gcc \
  -march=rv32im -mabi=ilp32 -mno-div \
  -nostdlib -ffreestanding -O1 \
  -T linker.ld \
  crt0.s main.c \
  -lgcc \
  -o prog.elf
```

If the program uses CSR instructions (interrupts), add `_zicsr` to the march string:
```bash
  -march=rv32im_zicsr -mabi=ilp32 -mno-div \
```

**Flag meanings**:
- `-march=rv32im[_zicsr]` : target ISA (base integer + multiply extension, optionally
  + control/status register instructions)
- `-mabi=ilp32` : 32-bit ABI (int/long/pointer all 32 bits)
- `-mno-div` : never emit hardware `DIV`/`DIVU`/`REM`/`REMU` (not implemented on this
  CPU) for variable-divisor division; route through `libgcc` instead
- `-nostdlib -ffreestanding` : no host OS, no standard library — this is bare-metal code
- `-T linker.ld` : use the custom memory layout
- `-lgcc` : link libgcc (needed for software division and, if used, software
  floating-point)

### 2. Verify no unsupported instructions were generated

```bash
riscv64-unknown-elf-objdump -d prog.elf | grep -E "\bdiv\b|\bmulh\b"
```
Should show no `div`/`divu`/`rem`/`remu`. `mulh`/`mulhu`/`mulhsu` are expected and fine
(implemented in hardware).

### 3. Extract the raw binary

```bash
riscv64-unknown-elf-objcopy -O binary prog.elf prog.bin
```

### 4. Convert to Logisim format

```bash
python3 bin2logisim.py prog.bin prog.txt
```

### 5. (If needed) Find a global variable's real address

```bash
riscv64-unknown-elf-nm prog.elf | grep <variable_name>
```

### 6. Load into Logisim

Right-click the RAM component → "Load Image..." → select `prog.txt`. Perform a full
reset (PC=0, state=0, all registers to 0) before running.

## Known limitations

- No real division hardware — `-mno-div` and constant-divisor optimization cover the
  practical cases, but `libgcc`'s own 64-bit integer division and floating-point
  division routines internally use `divu`, which is **not** implemented. Avoid
  `long long` division/modulo and floating-point division.
- No file system, no OS, no standard library (`printf`, `malloc`, etc. are unavailable).
