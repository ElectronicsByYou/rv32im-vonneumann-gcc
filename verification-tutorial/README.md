# RTL Verification Tutorial

A small, self-contained example of the verification workflow used to validate the RV32IM core in this repository.

It contains **one tiny circuit in two versions**:

- `rtl/mini_alu.sv`: a correct 8-bit ALU. All tests **pass**.
- `rtl/mini_alu_buggy.sv`: the same ALU with one deliberate bug. Some tests **fail**.

The **same tests** run on both. You will see what a passing run looks like and what a failing run looks like. You will also see how to find the bug from the error messages and the waveforms, and how to produce a verification report.

No prior knowledge of verification is assumed. If you know what a SystemVerilog module is and can type commands in a Linux terminal, you can follow this guide.

> **Where this fits in the project.** The RV32IM core's modules are verified with exactly this workflow, in [`rv32im/tb/`](../rv32im/tb/). That folder's [README](../rv32im/tb/README.md) documents the real testbenches, starting with the core's ALU. This tutorial is a smaller version of the same thing, made to be read first.

---

## Table of contents

1. [The idea in two minutes](#1-the-idea-in-two-minutes)
2. [Vocabulary](#2-vocabulary)
3. [The tools and what each one does](#3-the-tools-and-what-each-one-does)
4. [Installation](#4-installation)
5. [Folder layout](#5-folder-layout)
6. [The circuit under test](#6-the-circuit-under-test)
7. [Run 1: the correct design (everything passes)](#7-run-1-the-correct-design-everything-passes)
8. [Run 2: the buggy design (some tests fail)](#8-run-2-the-buggy-design-some-tests-fail)
9. [Finding the bug with waveforms (GTKWave)](#9-finding-the-bug-with-waveforms-gtkwave)
10. [The verification report](#10-the-verification-report)
11. [How to write the model file](#11-how-to-write-the-model-file)
12. [How to write the test file](#12-how-to-write-the-test-file)
13. [How to write the coverage plan](#13-how-to-write-the-coverage-plan)
14. [The Makefile, line by line](#14-the-makefile-line-by-line)
15. [What happens when you type `make`](#15-what-happens-when-you-type-make)
16. [Command cheat sheet](#16-command-cheat-sheet)
17. [Verifying your own module](#17-verifying-your-own-module)
18. [Troubleshooting](#18-troubleshooting)
19. [Going further](#19-going-further)

---

## 1. The idea in two minutes

You wrote a circuit. How do you know it is correct?

Testing a calculator you just built goes like this: you type `5 + 3`, you know the answer is `8`, and you check that it displays `8`. Verifying a circuit works the same way, repeated **thousands of times, automatically**:

```
                         test_mini_alu.py  (the examiner)
                                  │
         ┌────────────────────────┼────────────────────────┐
         │                        │                        │
   1. "give me             2. send a, b, op          3. "what is the
    input values"             to the circuit            right answer?"
         │                        │                        │
         ▼                        ▼                        ▼
  mini_alu_model.py          mini_alu.sv            mini_alu_model.py
  (CORNERS, random)        (computes result)          (expected())
                                  │                        │
                                  └──────── 4. compare ────┘
                                         PASS or FAIL
```

There are **two independent descriptions** of the same behaviour:

- the **RTL** (`mini_alu.sv`), written in SystemVerilog: the hardware;
- the **model** (`mini_alu_model.py`), written in Python, directly from the specification: the answer key.

The test sends the same inputs to both and checks that they agree. If they disagree, one of them misunderstood the specification. The model is a handful of simple lines with no bus widths or timing to worry about, so in practice the RTL is almost always the one at fault.

Why not just look at waveforms in a simulator? Because:

- you only check the cases you think of, while bugs hide in the ones you don't (overflow, negative numbers, unusual shift amounts);
- reading thousands of values by eye is slow and error-prone;
- after every change to the RTL, everything would have to be re-checked by hand.

Here, a machine checks ~17,000 cases in under a second, every time you type `make`. Waveforms are still useful, but **only to understand a failure**, not to decide whether the design works.

---

## 2. Vocabulary

| Term | Meaning |
|---|---|
| **RTL** | Register Transfer Level: the hardware description (`.sv` files). What we test. |
| **DUT** | Device Under Test: the RTL module being tested. In the Python code it is the object `dut`. |
| **Testbench** | Everything around the DUT that drives its inputs and checks its outputs. Here, the Python files in `tb/`. |
| **Test vector** | One set of inputs plus the expected outputs. For this ALU: `(a, b, op) → (result, zero)`, for example `(0xFF, 0x01, ADD) → (0x00, 1)`. |
| **Reference model** | An independent, simple implementation of the specification that computes the expected output for any input. |
| **Corner cases** | Hand-picked values that tend to break circuits: 0, 1, -1, the largest positive, the most negative… |
| **Random (biased)** | Random inputs, deliberately skewed towards interesting values, to find cases nobody thought of. |
| **Directed test** | A hand-written case whose expected answer is typed directly from the specification, without using the model. |
| **Seed** | The starting point of the random generator. Same seed = same random values = reproducible run. |
| **Code coverage** | Which lines of the RTL were executed, which bits toggled. Measured by the simulator. |
| **Functional coverage** | Which situations you care about (for example "an ADD that overflows") were observed. Defined by you. |
| **Waveform** | A recording of every signal's value over time, viewed in GTKWave. |
| **Regression** | Re-running every test after a change, to catch anything that broke. |

---

## 3. The tools and what each one does

| Tool | Role |
|---|---|
| **SystemVerilog** (`rtl/*.sv`) | The circuit. On its own, a text file: it does not compute anything. |
| **Verilator** | The simulator. Turns the `.sv` file into a C++ program that behaves exactly like the circuit, and runs it. |
| **cocotb** | A Python library that runs Python **inside** the simulation and gives it access to the circuit's signals: write inputs (`dut.a.value = 5`), let time pass (`await Timer(1, "ns")`), read outputs (`dut.result.value`). |
| **Python** (`tb/*.py`) | The model (the answer key), the coverage plan, and the tests (the examiner). |
| **make** | Runs everything with one command. The `Makefile` holds the settings. |
| **GTKWave** | Displays waveforms. Used only to debug a failure. |

Why Python for the tests? Because the model becomes trivial. Python integers have no fixed size and Python knows how to add, compare and shift, so the expected result of each operation fits on one line. The same model written in SystemVerilog would be as complicated as the circuit itself, and just as likely to contain a bug.

Why Verilator and not the simulator built into Vivado? cocotb cannot connect to Vivado's simulator. Verilator is also free, fast, and installs on a CI server in seconds. Vivado is still the tool for synthesis, timing and programming the FPGA.

---

## 4. Installation

These steps target **Ubuntu 22.04 or later**, either native or under **WSL** on Windows. Run them once.

### 4.1 System packages

```bash
sudo apt update
sudo apt install -y python3-venv make g++ liblz4-dev zlib1g-dev lcov
```

| Package | Why it is needed |
|---|---|
| `python3-venv` | to create an isolated Python environment for the project |
| `make` | to run the commands in the `Makefile` |
| `g++` | Verilator converts the circuit to C++, which must then be compiled |
| `liblz4-dev`, `zlib1g-dev` | needed to write waveform files (`dump.fst`) |
| `lcov` | optional, for the HTML code coverage view |

### 4.2 Verilator 5.036 or later, and GTKWave

cocotb needs **Verilator 5.036 or newer**. The version installed by `apt install verilator` is usually too old, so **don't use it**. Install **OSS CAD Suite** instead, a ready-made bundle with a recent Verilator and GTKWave:

```bash
cd ~
wget $(curl -s https://api.github.com/repos/YosysHQ/oss-cad-suite-build/releases/latest \
       | grep -o 'https://[^"]*linux-x64[^"]*\.tgz')
tar -xzf oss-cad-suite-linux-x64-*.tgz
echo 'export PATH="$PATH:$HOME/oss-cad-suite/bin"' >> ~/.bashrc
source ~/.bashrc
verilator --version        # must show 5.036 or later
```

Keep `$PATH` **first** in that line. OSS CAD Suite also ships its own Python and its own copy of cocotb, and they must not take priority over the project's.

### 4.3 Python environment and cocotb

From the folder that contains this README:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cocotb-config --version     # must show 2.x
```

A **virtual environment** (`.venv/`) is a private Python installation for this project. It keeps the system Python untouched, and `requirements.txt` lets anyone rebuild exactly the same environment. `.venv/` itself is never committed.

> **Every time you open a new terminal**, activate it again:
> ```bash
> source .venv/bin/activate
> ```
> Your prompt then starts with `(.venv)`. If it does not, `make` will pick the wrong cocotb and fail (see [Troubleshooting](#18-troubleshooting)).

---

## 5. Folder layout

```
verification-tutorial/
├── README.md                  ← this guide
├── requirements.txt           ← Python packages to install (cocotb)
├── .gitignore                 ← generated files that must never be committed
├── rtl/                       ← THE CIRCUITS (what is tested)
│   ├── mini_alu.sv            ←   correct version
│   └── mini_alu_buggy.sv      ←   version with one deliberate bug
├── tb/                        ← THE TESTBENCH (what tests them)
│   ├── Makefile               ←   settings + commands
│   ├── mini_alu_model.py      ←   reference model: the answer key
│   ├── mini_alu_coverage.py   ←   functional coverage plan
│   ├── test_mini_alu.py       ←   the tests: the examiner
│   └── tools/                 ←   generic tools, the same for every module
│       ├── funcov.py          ←     functional coverage counter
│       └── make_report.py     ←     report generator
└── docs/
    ├── report_good.md         ← sample report, correct design
    └── report_buggy.md        ← sample report, buggy design
```

The organisation rules, which you can reuse for any project:

- **The design and the tests are kept apart** (`rtl/` and `tb/`). The circuit never depends on test code.
- **One testbench folder per module.** In the RV32IM project this becomes `rv32im/tb/alu/`, `rv32im/tb/regfile/`, and so on.
- **Generic tools live in their own folder** (`tb/tools/` here, `rv32im/tb/common/` in the project). They know nothing about any specific circuit.
- **No spaces in folder or file names.** `make` handles them badly.

### What each file does

| File | Role | Talks to the circuit? | Changes for a new module? |
|---|---|---|---|
| `rtl/mini_alu.sv` | the design under test | it **is** the circuit | yes, it's your design |
| `tb/mini_alu_model.py` | computes the correct answer for any input, and provides input values | no, never | rewritten |
| `tb/mini_alu_coverage.py` | lists the situations that must be observed | no | rewritten |
| `tb/test_mini_alu.py` | drives inputs, reads outputs, compares with the model | **yes, the only one** | rewritten (same skeleton) |
| `tb/Makefile` | which files, which module, which options | no | copied, a few lines changed |
| `tb/tools/funcov.py` | generic counter for functional coverage | no | unchanged |
| `tb/tools/make_report.py` | turns the result files into a Markdown report | no | unchanged |

### Files created when you run the tests (never committed)

| File | Created by | Contains |
|---|---|---|
| `tb/sim_build/` | Verilator | the compiled simulator (one sub-folder per configuration) |
| `tb/results.xml` | cocotb | pass/fail of every test, in the standard JUnit format |
| `tb/funcov.json` | `funcov.py` | functional coverage detail |
| `tb/coverage.dat` | Verilator, with `COV=1` | code coverage data |
| `tb/dump.fst` | Verilator, with `WAVES=1` | waveforms |
| `tb/report_good.md`, `tb/report_buggy.md` | `make report` | the verification reports |

---

## 6. The circuit under test

`mini_alu` is an 8-bit ALU. It is **combinational**: no clock, no memory. Its outputs depend only on its current inputs.

| Port | Direction | Width | Meaning |
|---|---|---|---|
| `a` | input | 8 | first operand |
| `b` | input | 8 | second operand |
| `op` | input | 3 | which operation |
| `result` | output | 8 | the result |
| `zero` | output | 1 | `1` when `result` is `0` |

| `op` | Name | Result | Note |
|---|---|---|---|
| `000` | ADD | `a + b` | 8 low bits, the carry is dropped: `0xFF + 1 = 0x00` |
| `001` | SUB | `a - b` | 8 low bits: `0 - 1 = 0xFF` |
| `010` | AND | `a & b` | bitwise |
| `011` | OR | `a \| b` | bitwise |
| `100` | XOR | `a ^ b` | bitwise |
| `101` | SLT | `1` if `a < b` **as signed numbers**, else `0` | `0xFF` means -1, `0x80` means -128 |
| `110` | SLL | `a << b[2:0]` | only the 3 low bits of `b` count |
| `111` | SRL | `a >> b[2:0]` | zeros are shifted in |

This table is the **specification**. Both the RTL and the model are written from it.

**About signed numbers.** 8 bits can be read two ways. Unsigned, `0xFF` is 255. Signed (two's complement), `0xFF` is -1. The bits are the same: only the operation decides how to read them. SLT reads them as signed. This is exactly where the buggy version goes wrong.

---

## 7. Run 1: the correct design (everything passes)

```bash
cd tb
make
```

`make` with no options tests the correct design (`DESIGN=good` is the default). The first run takes a few seconds longer, because Verilator compiles the circuit.

### What you see

First, the compilation (lines starting with `verilator` and `g++`), then the simulation log:

```
 0.00ns INFO  cocotb.initialize   Seeding Python random module with 1792081734
 0.00ns INFO  cocotb.regression   running test_mini_alu.test_corners/op=add (1/18)
                                      Every pair of corner values (12 x 12 = 144 vectors per operation).
144.00ns INFO cocotb.regression   test_mini_alu.test_corners/op=add passed
...
17163.02ns INFO cocotb.mini_alu   Functional coverage mini_alu: 420/420 (100.0 %)
```

and finally the summary table:

```
** TEST                                       STATUS  SIM TIME (ns)
** test_mini_alu.test_corners/op=add           PASS         144.00
** test_mini_alu.test_corners/op=sub           PASS         144.00
...
** test_mini_alu.test_random/op=srl            PASS        2000.00
** test_mini_alu.test_directed                 PASS          11.00
** test_mini_alu.test_zz_functional_coverage   PASS           0.00
** TESTS=18 PASS=18 FAIL=0 SKIP=0
```

### How to read it

- **The time at the start of each line** is the simulation time, not the real time. Each vector takes 1 ns of simulated time, so `test_corners/op=add` (144 vectors) lasts 144 ns.
- **`Seeding Python random module with …`** is the seed of this run. Write it down if a random test ever fails, because it lets you replay exactly the same values (see [section 16](#16-command-cheat-sheet)).
- **18 tests** come from 4 test functions:

| Test | What it checks | Vectors |
|---|---|---|
| `test_corners/op=*` (×8) | every pair of corner values, for each operation | 8 × 144 |
| `test_random/op=*` (×8) | 2,000 biased random pairs, for each operation | 8 × 2,000 |
| `test_directed` | 11 cases with the answer written by hand | 11 |
| `test_zz_functional_coverage` | fails if any planned situation was never observed | – |

- **`TESTS=18 PASS=18 FAIL=0`** is the verdict. Nothing else needs to be read.

### Prove that the tests can fail

A test that cannot fail proves nothing. Before trusting a testbench, always break something on purpose and check that it is caught. That is what the buggy design is for.

---

## 8. Run 2: the buggy design (some tests fail)

```bash
make DESIGN=buggy
```

Same tests, other RTL file. The Makefile keeps a separate build for each design, so you can switch back and forth without cleaning.

### What you see

```
727.00ns ERROR  cocotb.mini_alu  slt a=00 b=80 : got result=01 zero=0, expected result=00 zero=1
728.00ns ERROR  cocotb.mini_alu  slt a=00 b=81 : got result=01 zero=0, expected result=00 zero=1
730.00ns ERROR  cocotb.mini_alu  slt a=00 b=ff : got result=01 zero=0, expected result=00 zero=1
...
866.00ns WARNING cocotb.regression  test_mini_alu.test_corners/op=slt failed
         AssertionError: slt: 70 wrong result(s) out of 144 vectors
...
WARNING cocotb.regression  test_mini_alu.test_directed failed
         AssertionError: slt a=ff b=01: got 00, expected 01
...
** test_mini_alu.test_corners/op=slt           FAIL
** test_mini_alu.test_random/op=slt            FAIL
** test_mini_alu.test_directed                 FAIL
** TESTS=18 PASS=15 FAIL=3 SKIP=0
```

`make` ends with an `Error` line. That is expected: `make` reports failure because tests failed.

### How to read the errors, step by step

1. **Which tests failed?** The table shows `test_corners/op=slt`, `test_random/op=slt` and `test_directed`. Every other operation passes, so **the problem is in SLT**. This is why there is one test per operation: the failure points straight at the culprit.

2. **What exactly is wrong?** Read the `ERROR` lines. Each one gives the inputs, what the circuit produced (`got`), and what the model expected:
   ```
   slt a=00 b=80 : got result=01 ..., expected result=00
   ```
   `a = 0x00` is 0, and `b = 0x80` is -128 when read as signed. "0 < -128" is false, so the answer is 0, but the circuit says 1.

3. **Look for the pattern.** Up to 10 errors are printed per test so that a pattern can appear. Here, every error has `a` and `b` with **different signs**: one has bit 7 at 0, the other at 1. When both have the same sign, SLT is right. And `0 < 128` would indeed be true **unsigned**. Conclusion: **the comparison is done unsigned instead of signed.**

4. **Confirm with the directed test.** `slt a=ff b=01: got 00, expected 01` reads "-1 < 1 should be true, the circuit says false". It's the same diagnosis, from a case written by hand from the specification.

5. **Fix the RTL.** In `rtl/mini_alu_buggy.sv` the SLT line is:
   ```systemverilog
   OP_SLT:  result = {7'b0, (a < b)};                     // unsigned comparison
   ```
   It should be:
   ```systemverilog
   OP_SLT:  result = {7'b0, ($signed(a) < $signed(b))};   // signed comparison
   ```
   (Don't actually fix it, so the example keeps working. The correct version is `mini_alu.sv`.)

Often the error messages are enough to find the bug, as they were here. When they are not, use the waveforms.

---

## 9. Finding the bug with waveforms (GTKWave)

A waveform shows every signal of the circuit over time. With ~17,000 vectors, the full waveform is unreadable, so the method is to **re-run only the smallest failing test** and look at the instant of the failure.

### Step 1: re-run one test, with waveforms

```bash
make DESIGN=buggy WAVES=1 COCOTB_TEST_FILTER=test_directed
```

- `WAVES=1` records every signal into `dump.fst`;
- `COCOTB_TEST_FILTER=test_directed` runs only that test, so time starts at 0 and the file is tiny.

The log shows:

```
8.00ns WARNING cocotb.regression  test_mini_alu.test_directed failed
       AssertionError: slt a=ff b=01: got 00, expected 01
```

### Step 2: work out *when* the bad vector was applied

`test_directed` applies one vector per nanosecond, in the order of its list:

| Time | Vector | |
|---|---|---|
| 0–1 ns | `add ff 01` | OK |
| 1–2 ns | `sub 00 01` | OK |
| 2–3 ns | `and f0 3c` | OK |
| 3–4 ns | `or f0 0f` | OK |
| 4–5 ns | `xor ff ff` | OK |
| **5–7 ns** | **`slt ff 01`** | **wrong**: read at 6 ns, then held 1 ns longer |
| 7 ns → | all inputs 0 | end of the test |

Why is the failing vector held from 5 to 7 ns, and why do the inputs drop to 0 afterwards? A waveform file only records **changes**. Without help, the file would end at the instant the last vector was applied, and that vector would be a zero-width line at the right edge, impossible to inspect. So, **only when a test is about to fail**, the helper `hold_for_waveform()` in `test_mini_alu.py` keeps the vector 1 ns longer and then changes the inputs. This gives the failing vector a visible width. It never runs when tests pass.

### Step 3: open GTKWave

```bash
gtkwave dump.fst &
```

(The `&` keeps the terminal usable while the window is open.)

### Step 4: display the signals

1. In the top-left panel (**SST**), click **`mini_alu`** (expand `TOP` first if it appears).
2. The panel below lists the module's signals: `a`, `b`, `op`, `result`, `zero`. Select them (Ctrl+click), then click **Append** at the bottom. They appear in the black wave area.
3. Keep them selected, then **right-click › Data Format › Hex**.
4. Click the **Zoom Best Fit** button (the square icon after the copy/paste icons), or use **Time › Zoom › Zoom Best Fit**. The time axis now spans the whole run (0 to 7 ns).

> If the axis shows **ps** instead of ns and nothing seems to change, you are zoomed in 1000× too far. Click Zoom Best Fit again.

### Step 5: put a marker on the failure

Click inside the **5–7 ns** interval. A vertical marker appears, and the column between the signal names and the waves shows each value **at the marker**:

```
a       = FF
b       = 01
op      = 5        (SLT)
result  = 00       ← expected 01
zero    = 1
```

Now make the meaning obvious: select `a` and `b`, then **right-click › Data Format › Signed Decimal**:

```
a       = -1
b       = 1
result  = 0        ← "-1 < 1" is true, so 1 was expected
```

Now switch `a` to **Decimal** (unsigned): it shows `255`. "255 < 1" is false, which gives the 0 the circuit produced. **The circuit compared the numbers as unsigned.** That is the bug.

### Step 6 (optional): useful GTKWave tricks

- **From / To** (top bar): type a start and end time, then **press Enter** after each one. Both values must lie inside the simulated time, or GTKWave rejects them. This matters for long tests.
- **Save the layout**: **File › Write Save File As › mini_alu.gtkw**. Next time, run `gtkwave dump.fst mini_alu.gtkw &` and the signals and formats come back.
- **Zoom**: the `+` / `-` buttons, or Ctrl + mouse wheel.

### Step 7: back to normal runs

```bash
make DESIGN=buggy           # or simply: make
```

Waveform recording slows the simulation down, so leave it off except when debugging. Thanks to the per-configuration build folders, no `make clean` is needed when you toggle `WAVES`.

> **On sequential circuits** (with a clock), waveforms become essential. The wrong value seen at one clock cycle is often caused several cycles earlier, and the waveform is how you trace it back.

---

## 10. The verification report

```bash
make report                 # correct design  → report_good.md
make report DESIGN=buggy    # buggy design    → report_buggy.md
```

`make report` re-runs all the tests with code coverage enabled, then calls `tools/make_report.py`, which writes a Markdown report. Open it in VS Code with **Ctrl+Shift+V** for the formatted preview, or view it on GitHub.

Examples are in [`docs/report_good.md`](docs/report_good.md) and [`docs/report_buggy.md`](docs/report_buggy.md). The dates, seeds and versions in them are the ones of the run that produced them.

### What the report contains

| Section | Content | Why it matters |
|---|---|---|
| **Verdict** | `PASS` or `FAIL`, and the number of tests passed | the answer, in one line |
| **Context** | date, RTL file, git commit, Verilator / cocotb / Python versions, random seed, replay command | anyone can know *what* was tested and reproduce it |
| **Summary** | tests passed/failed, simulated time, code coverage, functional coverage | how much was tested |
| **Test details** | one line per test | which part is broken |
| **Failures** | the message of each failing test (only if any) | where to start debugging |
| **Coverage holes** | every unexecuted RTL line and every unobserved situation | what was **not** tested |

Excerpt from the buggy design's report:

```markdown
**Verdict: FAIL** (15/18 tests passed)

## Failures
- `test_corners/op=slt`: slt: 70 wrong result(s) out of 144 vectors
- `test_random/op=slt`: slt: 946 wrong result(s) out of 2000 vectors
- `test_directed`: slt a=ff b=01: got 00, expected 01
```

### The two kinds of coverage, explained with the reports

| | Correct design | Buggy design |
|---|---|---|
| Code coverage, lines | 9 / 10 (90 %) | 9 / 10 (90 %) |
| Code coverage, toggle | 56 / 56 (100 %) | 56 / 56 (100 %) |
| Functional coverage | 420 / 420 (100 %) | 420 / 420 (100 %) |

Two lessons are hidden in this table.

**1. Coverage does not tell you whether the design is correct.** The buggy design has exactly the same coverage as the correct one. Coverage answers "*did I test enough?*". Only the tests, by comparing results, answer "*is it correct?*". You need both.

**2. A coverage hole is not always a missing test.** Both reports list one hole:

```
- code: `mini_alu.sv:47 (lines) case`
```

Line 47 is `default: result = '0;`. `op` has 3 bits, so its 8 possible values are all real operations: the `default` branch **can never be reached**. It is kept on purpose, because a `case` inside `always_comb` should always have a `default`. This is a *justified* hole. In a real project, you write that justification down next to the hole instead of chasing 100 %.

**Line and toggle coverage:**

- **Lines**: was each RTL line executed at least once?
- **Toggle**: did each bit of each signal go 0→1 **and** 1→0 at least once? A bit stuck at 0 during the whole simulation would hide any bug on that wire.

**Functional coverage:** see [section 13](#13-how-to-write-the-coverage-plan).

To see the RTL source annotated line by line with the number of executions (optional, needs `lcov`):

```bash
make report
make coverage-html
explorer.exe coverage_html\\index.html     # under WSL; on Linux: xdg-open coverage_html/index.html
```

---

## 11. How to write the model file

`tb/mini_alu_model.py` is the answer key. Writing a good model is the most important skill in this workflow.

### Rule 1: write it from the specification, never from the RTL

If you copy the RTL's logic into Python, you also copy its bugs, and the tests will pass anyway. Read the specification table in [section 6](#6-the-circuit-under-test) and translate each line into Python, as simply as possible.

The **only** thing copied from the RTL is the **interface**: which `op` code selects which operation.

### Rule 2: tell Python the width

Python integers have no size: `0xFF + 1` is `0x100`, a 9-bit number. The circuit only has 8 output wires, so the carry is lost and it outputs `0x00`. The model imitates this with a **mask**:

```python
WIDTH = 8
MASK = (1 << WIDTH) - 1      # = 0xFF
```

How `MASK` is built:

```
1 << 8        = 1 0000 0000    (a 1 followed by 8 zeros = 256)
(1 << 8) - 1  = 0 1111 1111    (8 ones = 255 = 0xFF)
```

It's the same idea as `1000 - 1 = 999` in decimal. Then `x & MASK` (bitwise AND) keeps the 8 low bits of `x` and clears everything above:

```
  0xFF + 0x01  = 1 0000 0000
& MASK         = 0 1111 1111
               = 0 0000 0000   → 0x00, like the circuit
```

It also turns Python's negative numbers into their 8-bit form: `-1 & 0xFF = 0xFF`.

### Rule 3: tell Python when a value is signed

Values travel between Python and the circuit as plain non-negative numbers (0 to 255). When an operation must read them as signed, the model converts them explicitly:

```python
def to_signed(x):
    return x - (1 << WIDTH) if x >> (WIDTH - 1) else x
```

If bit 7 is set (`x >> 7` is 1), the number is negative, so 256 is subtracted: `to_signed(0xFF) == -1` and `to_signed(0x80) == -128`.

### The operation table

```python
OPS = {
    "add": (0b000, lambda a, b: a + b),
    "sub": (0b001, lambda a, b: a - b),
    "and": (0b010, lambda a, b: a & b),
    "or":  (0b011, lambda a, b: a | b),
    "xor": (0b100, lambda a, b: a ^ b),
    "slt": (0b101, lambda a, b: int(to_signed(a) < to_signed(b))),
    "sll": (0b110, lambda a, b: a << (b & 0b111)),
    "srl": (0b111, lambda a, b: a >> (b & 0b111)),
}
```

Each entry is `name: (op code, formula)`. `lambda a, b: a + b` is a small unnamed function that takes `a` and `b` and returns `a + b`.

Compare the SLT line with the buggy RTL. The model calls `to_signed()` because the **specification** says "signed". The buggy RTL forgot. Two independent translations of the spec, and the comparison exposes the one that is wrong.

### The `expected()` function

```python
def expected(op, a, b):
    formula = OPS[op][1]
    return formula(a, b) & MASK
```

It picks the formula, applies it, and keeps 8 bits.

| Call | Formula gives | After the mask |
|---|---|---|
| `expected("add", 0xFF, 0x01)` | `256` | `0x00` |
| `expected("sub", 0x00, 0x01)` | `-1` | `0xFF` |
| `expected("slt", 0xFF, 0x01)` | `int(-1 < 1)` = `1` | `0x01` |
| `expected("sll", 0x01, 0x08)` | `1 << (8 & 7)` = `1 << 0` = `1` | `0x01` |

The expected `zero` flag needs no formula: it is simply `expected(...) == 0`.

### Input values

```python
CORNERS = [0x00, 0x01, 0x02, 0x07, 0x08, 0x7F, 0x80, 0x81, 0xFE, 0xFF, 0x55, 0xAA]
```

These are the values that break ALUs: zero, small numbers, the edges of the signed range (`0x7F` = +127, `0x80` = -128), -1 and -2, alternating bit patterns (every bit position active), and 7 / 8 for shifts (8 has `b[2:0] = 0`).

```python
def random_value():
    k = random.random()
    if k < 0.4: return random.getrandbits(WIDTH)                      # 40 % uniform
    if k < 0.6: return random.choice(CORNERS)                         # 20 % a corner
    if k < 0.8: return 1 << random.randrange(WIDTH)                   # 20 % one bit set
    return (random.choice(CORNERS) + random.randint(-2, 2)) & MASK    # 20 % near a corner
```

A uniform random 8-bit value is 0 only once in 256 draws (and a 32-bit value once in 4 billion). Mixing distributions makes the interesting values frequent while keeping 40 % of truly random ones for the cases nobody thought of.

### Why a simple model is so valuable

Suppose the adder in the RTL were built gate by gate (a ripple-carry adder), or the multiplier spread over several clock cycles. The model would still be `a + b` or `a * b`. The more complex and optimised the RTL, the more a one-line model is worth. You can even rewrite the RTL completely: as long as the tests pass, the behaviour has not changed.

---

## 12. How to write the test file

`tb/test_mini_alu.py` is the examiner, and the **only** file that talks to the circuit.

### Talking to the circuit with cocotb

```python
async def apply(dut, op, a, b):
    dut.a.value = a                    # write an input
    dut.b.value = b
    dut.op.value = OPS[op][0]          # the op code comes from the model's table
    await Timer(1, "ns")               # let the simulator run for 1 ns
    result = int(dut.result.value)     # read an output
    sample(op, a, b, result)           # functional coverage
    return result, int(dut.zero.value)
```

- **`dut`** is the circuit. `dut.a`, `dut.b`, `dut.op`, `dut.result` and `dut.zero` are its ports, **with the exact names used in the `.sv` file**.
- **`dut.a.value = a`** writes an input. The new value takes effect when the simulator runs.
- **`await Timer(1, "ns")`** hands control to the simulator, which applies the inputs, advances time by 1 ns and recomputes the outputs. Then Python resumes. That is why the test functions are `async`: they pause while simulated time passes.
- **`int(dut.result.value)`** reads the 8 output bits as a number. If an output is undriven (X or Z), this raises an error, which immediately reveals the problem.

### Checking many vectors with one comparison

```python
async def check_vectors(dut, op, vectors):
    errors = 0
    for a, b in vectors:
        got, zero = await apply(dut, op, a, b)
        exp = expected(op, a, b)
        exp_zero = int(exp == 0)
        if got != exp or zero != exp_zero:
            errors += 1
            if errors <= MAX_LOG:
                dut._log.error(f"{op} a={a:02x} b={b:02x} : got result={got:02x} zero={zero}, "
                               f"expected result={exp:02x} zero={exp_zero}")
    if errors:
        await hold_for_waveform(dut)
    assert errors == 0, f"{op}: {errors} wrong result(s) out of {len(vectors)} vectors"
```

Because the expected value is **computed**, a single comparison line checks every vector. Without a model, you would need one hand-written expected value per case.

Errors are **counted** rather than stopping at the first one, and up to `MAX_LOG` (10) are printed. Seeing several failures side by side reveals the pattern, as in [section 8](#8-run-2-the-buggy-design-some-tests-fail). `assert` is what turns the test red: if the condition is false, the test fails with that message.

### Declaring tests

```python
@cocotb.test()
@cocotb.parametrize(op=list(OPS))
async def test_corners(dut, op):
    await check_vectors(dut, op, [(a, b) for a in CORNERS for b in CORNERS])
```

- **`@cocotb.test()`** marks a function as a test. cocotb runs every marked function, in file order.
- **`@cocotb.parametrize(op=list(OPS))`** turns this one function into **one test per operation** (`test_corners/op=add`, `test_corners/op=sub`, …). A failure then names the faulty operation directly.
- **`[(a, b) for a in CORNERS for b in CORNERS]`** builds every pair of corner values: 12 × 12 = 144 vectors.

### The four tests and why each exists

| Test | Inputs | Expected answer from | Catches |
|---|---|---|---|
| `test_corners` | every pair of corner values | the model | bugs at the edges: overflow, sign, shift amounts |
| `test_random` | biased random values | the model | bugs nobody thought of |
| `test_directed` | hand-picked cases | **written by hand** from the specification | a mistake **in the model itself** |
| `test_zz_functional_coverage` | – | – | a test plan that is too weak |

Why `test_directed` does not use the model: if you misread the specification the same way twice, once in the RTL and once in the model, they agree and the other tests pass. Answers typed straight from the specification break that circle:

```python
("slt",  0xFF, 0x01, 0x01),    # -1 < 1 (signed)
("sll",  0x01, 0x08, 0x01),    # b = 8 -> b[2:0] = 0 -> no shift
```

`test_zz_functional_coverage` must stay **last in the file**. cocotb runs tests in file order, and this one reports on everything that ran before it.

### `hold_for_waveform()`

```python
async def hold_for_waveform(dut):
    await Timer(1, "ns")
    dut.a.value = 0
    dut.b.value = 0
    dut.op.value = 0
    await Timer(1, "ns")
```

It is called **only when a test is about to fail**, just before its `assert`, so that the failing vector stays visible in GTKWave (see [section 9](#9-finding-the-bug-with-waveforms-gtkwave)). It cannot disturb passing tests:

- it is skipped when there is no error;
- the test ends right after it anyway;
- it writes the signals directly instead of going through `apply()`, so nothing is counted in functional coverage;
- the ALU has no memory, so the next test is not affected.

---

## 13. How to write the coverage plan

`tb/mini_alu_coverage.py` lists the **situations you want to have observed**, called *bins*. The test calls `sample()` on every vector, and each bin counts how many times its situation occurred.

```python
CLASSES = ("zero", "one", "max_pos", "min_neg", "minus_one", "pos", "neg")

def classify(x):
    if x == 0x00: return "zero"
    if x == 0x01: return "one"
    if x == 0x7F: return "max_pos"
    if x == 0x80: return "min_neg"
    if x == 0xFF: return "minus_one"
    return "neg" if x >> 7 else "pos"
```

Every 8-bit value falls into one of seven classes. The plan then declares:

| Family | Example bin | Count |
|---|---|---|
| every operation × class of `a` × class of `b` | `slt.a_minus_one.b_one` | 8 × 7 × 7 = 392 |
| every operation giving a zero and a non-zero result | `xor.result_zero` | 16 |
| shifts by 0, by 7, and with `b ≥ 8` | `sll.b_ge_8` | 6 |
| carry / no carry, borrow / no borrow, SLT true / false | `add.carry` | 6 |
| **Total** | | **420** |

`test_zz_functional_coverage` fails if any bin is still at 0, and lists the missing ones:

```
WARNING   never observed: slt.a_min_neg.b_max_pos
```

Writing this file forces the key verification question: **which situations actually matter for this circuit?** Code coverage cannot answer it. The line `result = a + b` counts as "covered" after the very first addition, even if no addition ever overflowed. Functional coverage is how you make sure the overflow case was really tried.

The counter itself, `tools/funcov.py`, is generic. You declare bins, you hit them, and it computes the percentage and writes `funcov.json`. It also raises an error if you hit a bin that was never declared, which catches typos.

---

## 14. The Makefile, line by line

`tb/Makefile` holds the settings and defines the commands.

```makefile
SIM ?= verilator
TOPLEVEL_LANG ?= verilog
```

These choose the simulator and say that the top-level module is (System)Verilog. `?=` means "unless set on the command line", so `make SIM=icarus` would override it.

```makefile
DESIGN ?= good
ifeq ($(DESIGN),good)
RTL_FILE := $(PWD)/../rtl/mini_alu.sv
else ifeq ($(DESIGN),buggy)
RTL_FILE := $(PWD)/../rtl/mini_alu_buggy.sv
else
$(error DESIGN must be "good" or "buggy", not "$(DESIGN)")
endif
```

This selects the RTL file. `make` uses the correct one, `make DESIGN=buggy` the other. Both files define a module with the same name and the same ports, which is why the same tests run on both. This block is specific to the tutorial. A normal module has a single RTL file.

```makefile
VERILOG_SOURCES += $(RTL_FILE)
COCOTB_TOPLEVEL = mini_alu
COCOTB_TEST_MODULES = test_mini_alu
```

**These three settings are what you change for another module:**

- `VERILOG_SOURCES`: the `.sv` file(s) to compile. If your module instantiates sub-modules, add one `VERILOG_SOURCES +=` line per file;
- `COCOTB_TOPLEVEL`: the **module name** written in the `.sv` file (`module mini_alu (...)`), not the file name;
- `COCOTB_TEST_MODULES`: the Python test file, without `.py`.

```makefile
export PYTHONPATH := $(PWD)/tools:$(PYTHONPATH)
```

This lets the test files write `from funcov import FunctionalCoverage` even though `funcov.py` is in another folder.

```makefile
ifeq ($(WAVES),1)
EXTRA_ARGS += --trace --trace-fst --trace-structs
endif

ifeq ($(COV),1)
EXTRA_ARGS += --coverage
endif
```

These are optional switches. `WAVES=1` asks Verilator to record waveforms into `dump.fst`. `COV=1` asks it to count executed lines and toggled bits into `coverage.dat`. Both slow the simulation down, so they are off by default. The switch is named `COV` and not `COVERAGE` on purpose: cocotb already uses `COVERAGE` for something else (Python coverage), and using that name causes an error.

```makefile
SIM_BUILD := sim_build/$(DESIGN)$(if $(filter 1,$(WAVES)),_waves)$(if $(filter 1,$(COV)),_cov)
```

This gives each configuration its own build folder: `sim_build/good`, `sim_build/buggy_waves`, `sim_build/good_cov`, and so on. Switching designs or options never reuses a simulator compiled with other settings, so you never need `make clean` in between.

```makefile
include $(shell cocotb-config --makefiles)/Makefile.sim
```

This pulls in cocotb's own Makefile, which knows how to call Verilator, compile, run the simulation and write `results.xml`. It provides the default `make` target.

```makefile
report:
	rm -f coverage.dat funcov.json
	-$(MAKE) sim COV=1
	python3 tools/make_report.py --name $(COCOTB_TOPLEVEL) \
	    --source $(notdir $(RTL_FILE)) --out report_$(DESIGN).md
```

`make report` deletes old coverage data, runs every test with code coverage, then builds the report. The `-` before `$(MAKE) sim` tells `make` to continue **even if tests fail**, so a report is still written for a failing design. `make_report.py` then exits with an error code itself if anything failed. That is what turns a CI run red.

```makefile
coverage-html:
	verilator_coverage --write-info coverage.info coverage.dat
	genhtml coverage.info --output-directory coverage_html
```

`make coverage-html` produces an annotated HTML view of the RTL source (run it after `make report` or `make COV=1`).

```makefile
clean::
	rm -rf sim_build results.xml funcov.json coverage.dat coverage.info \
	       coverage_html dump.fst dump.vcd __pycache__ tools/__pycache__
```

`make clean` deletes everything generated. The `::` adds this cleanup to cocotb's own.

> **Lines under a target** (`report:`, `coverage-html:`, `clean::`) **must start with a Tab character, not spaces.** Otherwise `make` stops with `missing separator`. VS Code sometimes converts tabs to spaces: check the indicator at the bottom right of the window.

---

## 15. What happens when you type `make`

```
make
 │
 │ 1. Verilator reads mini_alu.sv and translates it into C++.
 │    The --vpi --public-flat-rw options make every signal reachable from outside.
 │
 │ 2. g++ compiles that C++, together with a small main program provided by
 │    cocotb, into an executable: sim_build/good/Vtop
 │    → this executable IS the circuit, running as a program.
 │
 │ 3. make starts it, telling it (through environment variables) which module
 │    is the top level and which Python file holds the tests.
 ▼
the simulator starts
 │
 │ 4. it loads Python inside itself
 │ 5. cocotb imports test_mini_alu.py and finds every @cocotb.test()
 │ 6. each test runs in turn and receives `dut`
 ▼
for every vector:
     dut.a.value = ...      cocotb writes the signal (through the VPI interface)
     await Timer(1, "ns")   the simulator advances 1 ns, the circuit computes
     dut.result.value       cocotb reads the signal
     expected(...)          the model computes the right answer
     compare                → PASS or FAIL
 │
 ▼
summary table + results.xml
```

**VPI** (Verilog Procedural Interface) is a standard way for external code to read and write signals inside a running simulation. cocotb uses it for every `dut.x.value`.

Steps 1 and 2 depend only on the RTL. If you change only Python files, the next `make` skips the compilation and starts almost immediately.

---

## 16. Command cheat sheet

Run these from `tb/`, with the virtual environment active.

| Command | What it does |
|---|---|
| `make` | run every test on the correct design |
| `make DESIGN=buggy` | run every test on the buggy design |
| `make COCOTB_TEST_FILTER=test_directed` | run only the tests whose name matches (a regular expression) |
| `make COCOTB_TEST_FILTER=slt` | run every test whose name contains `slt` |
| `make COCOTB_RANDOM_SEED=1792081734` | replay a run with exactly the same random values |
| `make WAVES=1 COCOTB_TEST_FILTER=…` | run one test and record waveforms into `dump.fst` |
| `gtkwave dump.fst &` | open the waveforms |
| `make COV=1` | run and measure code coverage |
| `make report` | full run with coverage, writes `report_good.md` |
| `make report DESIGN=buggy` | same for the buggy design, writes `report_buggy.md` |
| `make coverage-html` | annotated RTL source in `coverage_html/` |
| `make clean` | delete everything generated |

Options can be combined, for example:

```bash
make DESIGN=buggy WAVES=1 COCOTB_TEST_FILTER=test_directed
```

The typical debugging loop:

```
make                     → a test fails
read the ERROR lines     → often enough to find the bug
make WAVES=1 COCOTB_TEST_FILTER=<that test>
gtkwave dump.fst &       → marker at the failure time
fix the RTL
make                     → everything passes
make report              → before committing
```

---

## 17. Verifying your own module

### Checklist

1. **Create the folders.** Put your RTL file in `rtl/` and create a testbench folder next to this tutorial's `tb/` (or under `rv32im/tb/<module>/` in the main project). Copy `Makefile` and `tools/` into it.
2. **Edit the Makefile.** Remove the `DESIGN` block and set the three lines:
   ```makefile
   VERILOG_SOURCES += $(PWD)/../rtl/my_module.sv
   COCOTB_TOPLEVEL = my_module
   COCOTB_TEST_MODULES = test_my_module
   ```
   Replace `$(DESIGN)` with a fixed name in `SIM_BUILD` and in the `report` target.
3. **Write the specification down** before any code: for every input (and every internal state), what must the module do? If this is hard to answer, the design is not clear yet.
4. **Write `my_module_model.py`** from that specification. Copy only the interface from the RTL (port names, command codes), never its logic.
5. **Write the smallest possible test**: one vector, one `assert`. Run it and see it pass.
6. **Break it on purpose**, either with a wrong expected value or a small change in the RTL, and see it fail. Then undo.
7. **Write the full tests**: corners, random, directed with hand-written answers, and the coverage check last.
8. **Write `my_module_coverage.py`**: which situations matter for this module?
9. **Iterate** with `make` until every test passes. Use the waveforms for failures.
10. **Run `make report`.** Close every coverage hole, or write down why it can't be closed.

### What changes, what does not

| File | For a new module |
|---|---|
| model, coverage plan, tests | rewritten: this is where the thinking goes |
| `Makefile` | copied, 3 lines changed |
| `tools/funcov.py`, `tools/make_report.py` | unchanged |

Everything that knows about a specific circuit lives in three files. Everything else is generic plumbing, which is why the workflow scales to every module of the RV32IM core.

### Circuits with a clock

`mini_alu` is combinational. Most other modules (a register file, a UART, a whole CPU) have a **clock** and **internal state**, which changes three things:

- **the test generates the clock** and waits for clock edges instead of a fixed delay;
- **every test starts with a reset.** All the tests of a file run one after another in the same simulation, so registers and input values carry over from one test to the next. Resetting at the start of each test makes the tests independent of each other;
- **the model keeps its own state** (for a register file, a list of 32 values) and updates it every cycle, exactly as the hardware should.

A complete template for clocked tests, with these rules applied, is in section 13.4 of [`rv32im/tb/README.md`](../rv32im/tb/README.md).

---

## 18. Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `verilator: command not found` | Verilator not installed, or not on the `PATH` | install OSS CAD Suite ([4.2](#42-verilator-5036-or-later-and-gtkwave)), then `source ~/.bashrc` |
| `cocotb requires Verilator 5.036 or later` | the `apt` version of Verilator is too old | use OSS CAD Suite |
| `cocotb-config: command not found` | the virtual environment is not active | `source .venv/bin/activate` |
| `undefined reference to ...@GLIBC_2.38` while linking, with paths containing `oss-cad-suite/lib/python3.11/.../cocotb` | the virtual environment is not active, so the cocotb bundled with OSS CAD Suite is used | `source .venv/bin/activate`, check that `which cocotb-config` points into `.venv`, then `make clean && make` |
| `fatal error: lz4.h: No such file or directory` with `WAVES=1` | waveform library headers missing | `sudo apt install liblz4-dev zlib1g-dev` |
| `Coverage collection requested but coverage module not available` | `COVERAGE=1` was used instead of `COV=1` | use `make COV=1` |
| `Makefile: *** missing separator` | a line under a target is indented with spaces | indent it with a Tab |
| `ModuleNotFoundError: No module named 'funcov'` | the `PYTHONPATH` line is missing, or `tools/` was not copied | check both |
| `test_zz_functional_coverage` fails while the other tests pass | some planned situations never happened | read the `never observed:` lines, then add stimulus |
| `test_zz_functional_coverage` fails when using `COCOTB_TEST_FILTER` | only part of the tests ran, so part of the bins stayed empty | normal; judge coverage on full runs only |
| `ValueError` when reading `int(dut.x.value)` | the signal contains X or Z (undriven output, missing `case` branch) | inspect the RTL and the waveform |
| GTKWave shows a flat line and the time axis is in **ps** | zoomed in too far | click **Zoom Best Fit** |
| GTKWave ignores the From / To values | Enter was not pressed, or the time is outside the simulation | press Enter; stay within the simulated time |
| the last vector of a failing test is a thin line at the right edge | the waveform file stops at the last change | handled by `hold_for_waveform()`; keep it in your tests |
| everything is slow under WSL | the folder is on `/mnt/c/...` | clone the repository under `~/` |

---

## 19. Going further

- **The real thing**: [`rv32im/tb/README.md`](../rv32im/tb/README.md) applies this workflow to the RV32IM ALU (15 operations, ~77,500 vectors, 778 functional coverage bins), adds continuous integration on GitHub, and covers clocked modules.
- **cocotb documentation**: <https://docs.cocotb.org/>
- **Verilator**: <https://www.veripool.org/verilator/>
- **OSS CAD Suite**: <https://github.com/YosysHQ/oss-cad-suite-build>
- **GTKWave**: <https://gtkwave.sourceforge.net/>
