# RV32IM RISC-V CPU — Von Neumann Architecture

![Verification](https://github.com/ElectronicsByYou/rv32im-vonneumann-gcc/actions/workflows/verification.yml/badge.svg)

A multicycle RV32IM RISC-V CPU with CSR/interrupt support, built from scratch with a **unified Von Neumann memory**, designed to run real **GCC-compiled C programs**. It was first built and validated in **Logisim Evolution**, including a demo of a Tetris written in C and compiled with the RISC-V GCC toolchain. It is now being ported to **SystemVerilog** for a **Digilent Basys 3** FPGA board, where it forms a small microcontroller-style SoC with on-chip RAM and memory-mapped peripherals (buttons, UART, timer, VGA display).

Every instruction was implemented and validated **one at a time**, state by state, against the official RISC-V specification, not copied from a reference design. This README covers the whole project: the architecture, the instruction coverage, the test methodology, the GCC toolchain flow and the repository layout.

## Project status

| Part | State |
|---|---|
| Logisim CPU (48 instructions, CSR, external and timer interrupts) | Done, validated with a GCC-compiled Tetris demo |
| GCC toolchain flow (C to program image) | Done |
| Custom assembler for hand-written test programs | Done |
| Button input chain with VGA display (synchronizer, debounce, edge detect, VGA), see [`buttons/`](buttons/) | Synthesized, implemented and tested on the Basys 3; demo video on [YouTube](https://youtu.be/9VmqxnZ4VIM) |
| SystemVerilog port of the full CPU for the Basys 3 FPGA | In progress: verified module by module, see [`rv32im/`](rv32im/README.md) |
| Board bring-up (buttons, VGA, UART, then Tetris) | Next |

---

## 1. Architecture overview

- **ISA**: RV32IM + Zicsr + MRET (48 instructions)
- **Memory model**: Von Neumann — a single unified 64 KB RAM holds both code and data
- **Datapath**: multicycle, 5-state finite state machine (Fetch → Decode → Execute → Memory → Writeback)
- **Address map**:
  ```
  0x00000000 – 0x0000FFFF → unified RAM (64 KB): .text, .data, stack
  0x00010000 and above    → MMIO (buttons, LED matrix, counter, UART)
  ```
- **Control unit**: hand-built combinational logic (no microcode ROM for the main control signals), derived directly from RISC-V opcodes, `funct3`, and `funct7`

## 2. FSM states

```
State 0 — Fetch     : IR ← RAM[PC], PC ← PC+4, PC_old ← PC (address of current instruction)
State 1 — Decode    : register file read, immediate extraction
State 2 — Execute   : ALU computation
State 3 — Memory    : RAM access (load/store only)
State 4 — Writeback : register file write
```

Cycle length varies by instruction family:
- **Branch**: 3 states (0→1→2→0), no Memory or Writeback
- **Store**: 4 states (0→1→2→3→0), no Writeback
- **Everything else**: 5 states (0→1→2→3→4→0), with state 3 traversed empty when unused

The FPGA version adds wait states for the synchronous BRAM, see [`rv32im/`](rv32im/README.md).

## 3. Datapath components

| Address | Function |
|---|---|
| **PC / PC_old** | Program counter and captured address of the current instruction (needed for Branch/JAL/AUIPC PC-relative calculations) |
| **IR** | Instruction register, loaded at Fetch |
| **Register File** | 32×32-bit registers, x0 hardwired to zero, combinational read / synchronous write |
| **Sign Extender** | Produces `ImmExt` for all 5 immediate formats (I, S, B, U, J), each verified bit-for-bit against the spec |
| **ALU** | ADD, SUB, AND, OR, XOR, SLL, SRL, SRA, SLT, SLTU, MUL, MULH, MULHSU, MULHU — fully combinational |
| **MAR / MDR** | Memory address/data registers, fed directly from the ALU's raw combinational output (not the registered `ALUout`) to avoid a one-cycle timing bug |
| **LoadExtender** | Extracts and sign/zero-extends a byte or halfword from a 32-bit RAM word, based on `funct3` and the byte offset |
| **StoreMerger** | Read-modify-write to insert a byte or halfword into a 32-bit RAM word without disturbing the untouched bytes |
| **CSR file** | `mstatus`, `mie`, `mtvec`, `mepc`, `mcause`, … with trap and `MRET` handling |
| **Control Unit** | Produces all control signals from `opcode`, `funct3`, `funct7`, state, `Zero`, and `ALUResult` |

## 4. Instruction set coverage

| Group | Instructions | Status |
|---|---|---|
| R-type arithmetic | ADD, SUB, AND, OR, XOR, SLL, SRL, SRA, SLT, SLTU | Implemented and tested |
| I-type arithmetic | ADDI, ANDI, ORI, XORI, SLLI, SRLI, SRAI, SLTI, SLTIU | Implemented and tested |
| Load / Store | LB, LH, LW, LBU, LHU, SB, SH, SW | Implemented and tested (all byte and halfword positions) |
| Branch | BEQ, BNE, BLT, BGE, BLTU, BGEU | Implemented and tested |
| Jump | JAL, JALR | Implemented and tested (arbitrary `rd`, nonzero JALR offset) |
| Upper immediate | LUI, AUIPC | Implemented and tested |
| M extension | MUL, MULH, MULHSU, MULHU | Implemented |
| Zicsr / privileged | CSRRW, CSRRS, CSRRC, CSRRWI, CSRRSI, CSRRCI, MRET | Implemented |
| Not implemented | DIV, DIVU, REM, REMU, ECALL, EBREAK, FENCE | – |

## 5. Testing methodology

Every instruction (or logical group of instructions) has a dedicated markdown document, following a consistent format:
1. Official RISC-V semantics
2. Binary field decomposition
3. Assembled test program (built with the custom two-pass C assembler, see §7)
4. Control signal equations specific to that instruction
5. Full state-by-state trace (every clock tick, every register write)
6. Pass/fail result

For instructions with several sub-variants sharing a mechanism (the 6 branches, the 10 R-type ALU ops), a **bitmask diagnostic technique** was used: each variant increments a result register by a distinct power of two, so a single final value reveals, bit by bit, which variants pass or fail.

Beyond the instruction tests, two small real programs served as integration tests: an **iterative Fibonacci sequence** and **powers of two**, both pushed past 32-bit signed overflow to also exercise a 32-bit decimal display circuit.

## 6. Path to GCC compatibility

A `riscv64-unknown-elf-gcc` toolchain (multilib `rv32im/ilp32`) targets this ISA/ABI.

**Works without extra hardware**
- Integer arithmetic, including `/` and `%`, when compiled with `-mno-div` (software division instead of the unimplemented `DIV`/`DIVU`).
- `float`/`double` addition, subtraction and multiplication, through the software routines of `libgcc`.

**Known limitation**
- `libgcc`'s floating-point division and 64-bit integer division use the hardware `divu` instruction internally, and the prebuilt library assumes it exists, so `-mno-div` on your own code does not protect against it. Avoid floating-point division and `long long` division/modulo until a hardware divider exists, or rebuild `libgcc` with `-mno-div`.

## 7. Custom assembler

A two-pass C assembler (`lexer.c` / `symbols.c` / `encoder.c` / `output.c`) was used to hand-assemble `.s` test programs into Logisim's `v2.0 raw` hex format, independently of GCC. It supports the implemented instructions, ABI register names, labels with relative branch/jump resolution, and the `imm(rs)` syntax. It is kept separate from the GCC pipeline: it is for quick hand-written tests, while GCC's own assembler and linker handle real C compilation.

## 8. FPGA port (Basys 3)

The CPU is being ported to SystemVerilog and verified module by module, with a testbench, a simulation log, lint and synthesis notes per module. Two independent checks are used: Vivado xsim locally (reference results) and Icarus Verilog in a GitHub Actions workflow on every push.

Details, module status table and instructions to run the simulations are in [`rv32im/README.md`](rv32im/README.md).

The button input chain and the VGA display were first built and validated on the board as a separate topic, in [`buttons/`](buttons/): synthesis and implementation reports, and a test on the Basys 3. A demo video of that test is available on [YouTube](https://youtu.be/9VmqxnZ4VIM).

## 5. Repository structure

```
rv32im/            — SystemVerilog / Vivado project (Basys 3 port), with its own README
logisim/           — Logisim Evolution project files
riscv-assembler/   — custom two-pass RISC-V assembler (C source)
gcc_pipeline/      — GCC toolchain flow: C source to program image
Tetris/            — Tetris program
Programs/          — test programs
buttons/           — button input chain (synchronizer, debounce, edge detect) with VGA display: synthesized, implemented and tested on the Basys 3
GridTest/, VGATest/ — earlier hardware experiments (LED grid, VGA output)
Demo video/        — Logisim demo
.github/           — CI workflow
```

## 10. Roadmap

- [x] RV32IM + Zicsr + MRET in Logisim, Tetris demo with GCC
- [x] SystemVerilog port of the CPU and peripherals
- [x] CI with Icarus Verilog
- [ ] Verification of every SystemVerilog module (see [`rv32im/`](rv32im/README.md))
- [ ] Top-level synthesis and implementation, timing and constraint checks
- [ ] Board bring-up: buttons, VGA, UART, then Tetris
- [ ] Optional: hardware divider for DIV/DIVU/REM/REMU

---

*Built and debugged step by step against the official RISC-V ISA specification.*
