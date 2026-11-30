# RV32IM CPU — SystemVerilog port for the Basys 3

![Verification](https://github.com/ElectronicsByYou/rv32im-vonneumann-gcc/actions/workflows/verification.yml/badge.svg)

SystemVerilog port of the RV32IM + Zicsr + MRET multicycle CPU (48 instructions) to a **Digilent Basys 3** FPGA (Artix-7), together with on-chip RAM and memory-mapped peripherals (buttons, UART, timer, VGA display) as a microcontroller-style SoC. The target application is a Tetris written in C. The CPU was first validated in Logisim; this folder contains the FPGA version and its verification. For the whole project, see the [main README](../README.md).

![CPU architecture](docs/cpu_architecture.png)

---

## 1. Status

| Stage | State |
|---|---|
| Logisim implementation (48 instructions, interrupts) | Done, validated with a GCC-compiled Tetris demo |
| FPGA adaptation (button synchronizer + debounce, VGA, UART, wait states for synchronous BRAM) | Mostly done |
| External interrupt mechanism and display | Validated in simulation |
| Module-by-module verification (testbench, xsim log, lint, synthesis notes) | In progress (table below) |
| Top-level assembly: synthesis, implementation, timing and constraint checks | Next |
| Board test (buttons, VGA, UART, then Tetris) | Next |

### Module status

Reference results are produced with **Vivado xsim**; the CI re-runs every testbench present in the repository with **Icarus Verilog** as an independent second check.

| Module | Description | xsim | Lint | Synthesis |
|---|---|---|---|---|
| [`alu`](docs/modules/alu.md) | 14 operations incl. MUL/MULH/MULHSU/MULHU | 22/22 checks | 2 expected warnings | pending |
| `pc` | Program counter, trap and MRET targets | pending | – | – |
| `regfile` | 32×32 register file | pending | – | – |
| `sign_extender` | I/S/B/U/J immediates | pending | – | – |
| `load_extender`, `store_merger` | Sub-word loads and read-modify-write stores | pending | – | – |
| `ram` | Synchronous RAM (BRAM) | pending | – | – |
| `control_unit` | FSM and control signals | pending | – | – |
| `csr_file` | CSRs, trap and MRET logic | pending | – | – |
| `mmio_decoder` | Memory-mapped I/O decoding | pending | – | – |
| `synchronizer`, `debounce`, `edge_detect`, `buttons` | Button input chain | pending | – | – |
| `uart_tx` | UART transmitter | pending | – | – |
| `vga_timing`, `vga_matrix` | VGA output, 10×20 grid | pending | – | – |
| `cpu_top`, `top` | CPU and Basys 3 top level | pending | – | – |

The button input chain and VGA display were already synthesized, implemented and tested on the board in the [`buttons/`](../buttons/) topic; the modules above are being re-verified here with testbenches and archived logs.

Each module page in `docs/modules/` contains the ports, behaviour, testbench checks, results and synthesis notes. Raw simulator logs are in `docs/sim_results/`.

## 2. Architecture overview

- **ISA**: RV32IM + Zicsr + MRET — 48 instructions
- **Memory model**: Von Neumann — one unified 64 KB RAM holds code and data
- **Datapath**: multicycle, controlled by a finite state machine
- **Interrupts**: external (button) and timer, taken at the fetch stage, with CSRs and `MRET`
- **Address map**:
  ```
  0x00000000 – 0x0000FFFF → unified RAM (64 KB): .text, .data, stack
  0x00010000              → buttons (bit 0 left, 1 right, 2 up, 3 down)
  0x00010004 – 0x00010028 → LED matrix columns
  0x0001002C              → free-running counter
  0x00010030              → UART TX
  ```
- **Control unit**: hand-built logic derived directly from RISC-V `opcode`, `funct3` and `funct7`

### FSM

Logisim version (5 states):

```
State 0 — Fetch     : IR ← RAM[PC], PC ← PC+4, PC_old ← PC
State 1 — Decode    : register file read, immediate extraction
State 2 — Execute   : ALU computation
State 3 — Memory    : RAM access (load/store only)
State 4 — Writeback : register file write
```

FPGA version: the same sequence with extra **wait states** (`FETCH_WAIT`, `MEM_WAIT`) because the BRAM output is synchronous, plus a `HALT` state. Stores are read-modify-write. `MEM_WAIT` also stalls while the UART is busy.

## 3. Datapath components

| Block | Role |
|---|---|
| **PC / PC_old** | Program counter and address of the current instruction (needed for branches, JAL, AUIPC) |
| **IR** | Instruction register, loaded at fetch |
| **Register file** | 32×32-bit registers, x0 hardwired to zero |
| **Sign extender** | Immediates for the 5 formats (I, S, B, U, J) |
| **ALU** | ADD, SUB, AND, OR, XOR, SLL, SRL, SRA, SLT, SLTU, MUL, MULH, MULHSU, MULHU — combinational |
| **MAR / MDR** | Memory address and data registers |
| **Load extender** | Extracts and sign/zero-extends a byte or halfword from a RAM word |
| **Store merger** | Inserts a byte or halfword into a RAM word without disturbing the other bytes |
| **CSR file** | `mstatus`, `mie`, `mtvec`, `mepc`, `mcause`, … and trap / `MRET` handling |
| **Control unit** | Produces the control signals from `opcode`, `funct3`, `funct7`, state and flags |
| **Peripherals** | Button chain (synchronizer, debounce, edge detect), UART TX, timer, VGA timing and matrix |

## 4. Verification

Two independent checks are used.

| | Vivado xsim (local) | Icarus Verilog (CI) |
|---|---|---|
| Role | Reference results, logs archived in `docs/sim_results/` | Automatic second check on every push and pull request |
| Trigger | Manual: `run_tb <testbench>` in the Vivado Tcl console | GitHub Actions workflow `verification` |

Every testbench is self-checking and prints one `[ OK ]` or `[FAIL]` line per named check. Paths below are given from the repository root.

```tcl
# Vivado Tcl console, once per session
source <repo>/rv32im/tools/run_xsim.tcl
run_tb tb_alu        ;# writes rv32im/docs/sim_results/tb_alu.log
```

```bash
# Icarus Verilog (also run by the CI)
bash rv32im/tools/run_tests.sh            # every testbench present in rv32im/tb/
bash rv32im/tools/run_tests.sh tb_alu     # only the matching ones
```

## 5. Folder structure

```
rtl/       — SystemVerilog modules, one per file
tb/        — self-checking testbenches (tb_<module>.sv)
progs/     — program images (.hex) used by the system testbenches
xdc/       — Basys 3 constraints
tools/     — run_xsim.tcl (xsim runner), run_tests.sh (Icarus / CI)
docs/      — cpu_architecture.png, modules/ (one page per module), sim_results/ (xsim logs)
prog.hex   — default program image loaded into the RAM (Tetris)
```

## 6. Roadmap

- [x] SystemVerilog port of the CPU and peripherals
- [x] CI with Icarus Verilog
- [ ] xsim results, lint and synthesis notes for every module
- [ ] Top-level synthesis and implementation: resource usage, timing at 100 MHz (the three combinational multipliers of the ALU are the point to watch), constraint checks
- [ ] Board bring-up: buttons, VGA, UART, then Tetris