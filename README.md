# RV32IM + Zicsr RISC-V CPU — Logisim Evolution design, SystemVerilog FPGA port

![Verification](https://github.com/ElectronicsByYou/rv32im-vonneumann-gcc/actions/workflows/verification.yml/badge.svg)

A **32-bit RISC-V CPU with 48 instructions** (RV32I + the multiplication half of M + Zicsr + `MRET`),
multicycle, with a **unified Von Neumann memory**, machine-mode **interrupts**, memory-mapped I/O,
and a toolchain based on the real **GCC** RISC-V compiler.

The project has two stages:

| Stage | What | Status |
|---|---|---|
| **1. Logisim Evolution** | The whole CPU hand-built from gates and small components, tested instruction by instruction, running GCC-compiled C programs, interrupts, and a playable Tetris-like game on an LED matrix | **Functional** |
| **2. SystemVerilog on Basys 3** (Artix-7) | Port of the same architecture to an FPGA, with unit testbenches (Vivado simulator), and a Vivado synthesis / implementation / board-test report | **In progress** — see [FPGA port status](#fpga-port-status) |

> Nothing here was copied from a reference design: every instruction was implemented and checked
> against the official RISC-V specification, one at a time.

---

## Demo

**Logisim: Tetris-like game running on the CPU** (button input, timer + button interrupts, LED matrix, score over the TTY):

See the demo here -> https://youtu.be/xdqeoaXTH6A

**Basys 3 board** — _to be added once the CPU runs on the board_ (VGA grid driven by the CPU's LED-column registers, 4 push buttons as controls).

---

## 1. Architecture overview

- **ISA**: RV32I (37 instructions) + M extension, multiplication only (4) + Zicsr (6) + `MRET` = **48 instructions**
- **Memory model**: Von Neumann — one unified 64 KB RAM holds code, data and stack
- **Datapath**: multicycle, hand-wired control unit (no microcode ROM)
- **Interrupts**: machine mode, external (push button) and timer, through a small CSR file
- **Address map**:
  ```
  0x00000000 – 0x0000FFFF → unified RAM (64 KB): .text, .data, stack
  0x00010000 and above    → MMIO
  ```

### Memory-mapped I/O

| Address | Function |
|---|---|
| `0x00010000` | push buttons (read, bits 3..0 = R, L, D, U) |
| `0x00010004`–`0x00010028` | LED matrix columns 0..9 (write), one bit per row |
| `0x0001002C` | free-running counter (read) |
| `0x00010030` | TTY: write a byte → serial output |
| `0x00010034` | TTY status (read, bit 0 = busy) — FPGA version |

## 2. Instruction set (48 instructions)

| Group | Instructions | Count |
|---|---|---|
| Upper immediate / jumps | LUI, AUIPC, JAL, JALR | 4 |
| Branches | BEQ, BNE, BLT, BGE, BLTU, BGEU | 6 |
| Loads | LB, LH, LW, LBU, LHU | 5 |
| Stores | SB, SH, SW | 3 |
| Immediate ALU | ADDI, SLTI, SLTIU, XORI, ORI, ANDI, SLLI, SRLI, SRAI | 9 |
| Register ALU | ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND | 10 |
| M extension (multiply) | MUL, MULH, MULHSU, MULHU | 4 |
| Zicsr | CSRRW, CSRRS, CSRRC, CSRRWI, CSRRSI, CSRRCI | 6 |
| Privileged | MRET | 1 |
| **Total** | | **48** |

**Not implemented**: `DIV`, `DIVU`, `REM`, `REMU` (a hardware divider needs multi-cycle stalling;
C code is compiled with `-mno-div`), and `FENCE`, `ECALL`, `EBREAK` (no operating system, single hart).
The FPGA version stops in a `HALT` state and lights `led[15]` on any unimplemented or illegal instruction.

**CSRs**: `mstatus` (MIE, MPIE), `mie` (MTIE, MEIE), `mtvec`, `mepc`, `mcause`
(`0x80000007` timer, `0x8000000B` external), `mip` (latched pending bits, read-only).

## 3. Logisim Evolution design

### FSM

```
State 0 — Fetch      : IR ← RAM[PC], PC ← PC+4, PC_old ← PC (address of the current instruction)
State 1 — Decode     : register-file read, immediate extraction
State 2 — Execute    : ALU computation, CSR access
State 3 — Memory     : RAM access (load/store only)
State 4 — Writeback  : register-file write, JAL/JALR/MRET PC update
```

Branch: 3 states. Store: 4 states. Everything else: 5 states.

### Datapath

| Block | Role |
|---|---|
| **PC / PC_old** | Program counter and the address of the instruction being executed (for Branch/JAL/AUIPC) |
| **IR** | Instruction register |
| **Register file** | 32×32-bit, x0 hardwired to zero, combinational read / synchronous write |
| **Sign extender** | `ImmExt` for I, S, B, U, J formats |
| **ALU** | ADD, SUB, AND, OR, XOR, SLL, SRL, SRA, SLT, SLTU, MUL, MULH, MULHSU, MULHU |
| **MAR / MDR / ALUout** | Memory address, memory data, registered ALU result |
| **LoadExtender / StoreMerger** | Byte/halfword extraction on loads; read-modify-write merge on stores |
| **CSR file** | The six CSRs above, trap entry and `MRET` |
| **Control unit** | Hardwired: opcode/funct comparators, a small ROM for `ALUop`, and per-state equations |

### Testing method

Each instruction (or group of instructions) was first tested **individually, cycle by cycle**, with a dedicated
test program. Each one has its own folder in [`Programs/`](Programs/) containing:

- a **`README.md`**: official RISC-V semantics, field decomposition, control-signal equations, a full
  clock-by-clock trace, and the pass/fail result;
- an **`asm/`** folder with the test program in assembly;
- a **`hex/`** folder with the same program as a `.txt` file in Logisim's `v2.0 raw` format, ready to be loaded into the RAM in Logisim Evolution.

### C programs with GCC

```bash
riscv64-unknown-elf-gcc -march=rv32im -mabi=ilp32 -mno-div \
  -nostdlib -ffreestanding -O1 -T linker.ld \
  crt0.s main.c -lgcc -o prog.elf
riscv64-unknown-elf-objcopy -O binary prog.elf prog.bin
python3 bin2logisim.py prog.bin prog.txt        # Logisim "v2.0 raw" image
```

- `crt0.s` sets `sp` and `gp`, clears `.bss`, calls `main()`. Since CSR instructions are implemented, C code can set `mtvec` and enable interrupts.
- GCC-compiled Fibonacci and factorial + division/modulo programs were run in Logisim.
- `-mno-div` routes `/` and `%` to a software routine. **Remaining risk**: the prebuilt `libgcc` contains `divu` in floating-point division and 64-bit division, so avoid those until `libgcc` is rebuilt without hardware division.
- Never hardcode a RAM address for a result: use a global variable and find its address with `nm`.

### Interrupts and the Tetris-like game

The game is plain C ([`Tetris/main_tetris_complete.c`](Tetris/main_tetris_complete.c)), compiled with GCC; the resulting program, in Logisim's `v2.0 raw` format and ready to load into the RAM, is [`Tetris/tetris_complete_test.txt`](Tetris/tetris_complete_test.txt). It has seven pieces with four rotations each, a 10-column LED matrix
(one MMIO register per column), push-button input, a timer interrupt driving the fall speed, an external
interrupt on button press, and score / high score printed over the TTY.

## 4. SystemVerilog port (Basys 3)

The port keeps the architecture and the control equations; what changes is the memory.
The Logisim RAM was asynchronous; the FPGA block RAM has a **one-cycle read latency**.

| | Logisim | SystemVerilog |
|---|---|---|
| FSM | 5 states | 7 states + `HALT`: `FETCH`, `FETCH_WAIT`, `DECODE`, `EXECUTE`, `MEMORY`, `MEM_WAIT`, `WB` |
| RAM | asynchronous read | synchronous, 1-cycle read latency |
| Store | read-modify-write inside one state | word read in `MEMORY`, merged and written at the end of `MEM_WAIT` |
| State counter reset | `RESET_CTR` | next-state logic |
| Illegal instruction | not detected | `HALT`, `led[15]` on |
| Interrupt | handled with the state counter | taken in `FETCH`, `PC ← mtvec` |

Modules (RTL in `rtl/`, one testbench per module in `tb/`):

| File | Role |
|---|---|
| `alu.sv`, `regfile.sv`, `pc.sv`, `sign_extender.sv` | arithmetic, registers, program counter, immediates |
| `load_extender.sv`, `store_merger.sv`, `ram.sv` | memory path |
| `control_unit.sv` | FSM + hardwired decoder + illegal-instruction detection |
| `csr_file.sv`, `mmio_decoder.sv`, `cpu_top.sv` | CSRs and interrupts, I/O decoding, assembly of the CPU |
| `uart_tx.sv` | serial output (TTY) |
| `vga_timing.sv`, `vga_matrix.sv` | 640×480 VGA timing and the LED-matrix grid renderer |
| button chain | synchronizer → debounce → edge detect |

### Verification approach

- One unit testbench per module, with **hand-written expected values**, run in the **Vivado simulator (xsim)**.
- Planned for the full CPU: program tests (the Logisim test programs and the GCC-compiled ones), checked against expected register/memory/TTY results, and interrupt tests (external and timer interrupt injected at different clock phases, masked interrupts).
- Optional: an independent software reference model of the ISA to compare instruction traces.

Simulation passing is not a proof of correctness: the design is not formally verified.

### Vivado reports

Each design that goes to the board has a report (`REPORT.md`) built the same way:
**A. synthesis** (log check, utilization, inferred structures, constraints, timing, warnings → GO/NO-GO),
**B. implementation** (post-route timing, utilization, critical path, DRC, methodology, power → GO/NO-GO),
**C. board test** (setup, a table of tests with expected and observed values, photos). Raw reports are in each design's `reports/` folder and are regenerated with the Tcl scripts in its `scripts/` folder.

### FPGA port status

| Item | Status |
|---|---|
| RTL for the datapath, control unit, UART with unit testbenches | simulated in Vivado xsim (update when each testbench is confirmed) |
| Buttons + VGA test design: synthesis and implementation (100 MHz, Vivado 2025.2) | done, timing met, see [`buttons/REPORT.md`](buttons/REPORT.md) |
| Buttons + VGA test design on the board | to do (template ready in REPORT.md §C) |
| CSR file, MMIO decoder and CPU top assembly | in progress |
| Full-CPU simulation (test programs, interrupts) | to do |
| Full-CPU synthesis, implementation, multiplier timing at 100 MHz | to do |
| CPU on the board: GCC programs, TTY output | to do |
| Tetris on the board: VGA grid + 4 buttons + interrupts | to do |
| Frequency sweep on the final design | optional |

This table is updated as each step is validated; an item is only marked done with its report or test output committed.

## 5. Repository structure

```
Programs/               one folder per instruction (README.md, asm/, hex/) plus integration tests
Tetris/                 the game: main_tetris_complete.c and its compiled hex program tetris_complete_test.txt
gcc_pipeline/           C → Logisim toolchain: crt0.s, linker script, bin2logisim.py, documentation
riscv-assembler/        custom two-pass assembler (C)
logisim/                Logisim Evolution project
Demo video/             demo videos
rv32im/                 SystemVerilog port of the CPU (RTL, testbenches, constraints)
buttons/                buttons + VGA test design (RTL, testbenches, constraints, scripts, reports, REPORT.md)
VGATest/, GridTest/     early VGA experiments for the FPGA display
verification-tutorial/  verification tutorial and examples
.github/                continuous-integration workflow
```

## 6. Roadmap

- [x] Logisim CPU, 48 instructions, validated one by one
- [x] GCC pipeline (C → Logisim)
- [x] CSR file, interrupts, `MRET`
- [x] Tetris-like game with buttons, timer interrupt and TTY score (Logisim)
- [x] SystemVerilog datapath modules, control unit and unit testbenches
- [x] Buttons + VGA design through Vivado synthesis and implementation
- [ ] CSR file, MMIO decoder, CPU top, then full-CPU simulation
- [ ] Full-CPU synthesis and implementation report; multiplier timing at 100 MHz
- [ ] CPU on the Basys 3, then Tetris with VGA output
- [ ] Optional: MMCM with a faster CPU clock and a 25 MHz pixel enable
- [ ] Optional: hardware divider, or `libgcc` rebuilt with `-mno-div`