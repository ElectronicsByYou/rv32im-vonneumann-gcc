# buttons/ — from a mechanical button to a clean signal (synchronizer, debounce, edge detector)

This folder explains and tests the **3 stages** that turn a Basys 3 pushbutton into a signal the CPU
and the game can use:

```
 btn_raw ──► [1] synchronizer ──► [2] debounce ──► button_value ──► [3] edge detector ──► irq_ext
 (asynchronous,  2 flip-flops      one counter      (clean, one bit    (any-button)        (1 pulse
  bounces)       meta → sync       per button,       per button,                            per press)
                                   10 ms             4 bits)
```

| Stage | Problem solved | Mechanism | Cost |
|---|---|---|---|
| 1. Synchronizer | The button is not synchronous to the clock → **metastability** | 2 flip-flops in series (`meta`, `sync`) | 2 cycles of latency |
| 2. Debounce | The contact **bounces** for a few ms (0 1 0 1 0 1…) | Counter: a new level is accepted only if it stays stable for `DEBOUNCE_CYCLES` cycles | 10 ms of latency |
| 3. Edge detector | A press lasts ~200 ms = 20 million cycles, but we want **one** event | `irq_ext = btn_any & ~btn_prev` | 1 flip-flop |

One module per stage (`rtl/synchronizer.sv`, `rtl/debounce.sv`, `rtl/edge_detect.sv`), assembled in
`rtl/buttons.sv` (parameters `N=4`, `DEBOUNCE_CYCLES=1_000_000`). Each stage has its own testbench;
`tb_buttons.sv` tests the whole chain.

---

## 1. Two-flip-flop synchronizer

The button changes at an arbitrary moment relative to the 100 MHz clock. If the input changes **inside the
setup/hold window** of a flip-flop, its output can stay for a while between 0 and 1 (**metastability**) and then
fall randomly to 0 or 1. The intermediate state resolves like `e^(t/τ)` (positive feedback loop inside the
flip-flop).

```systemverilog
(* ASYNC_REG = "TRUE" *) logic [N-1:0] meta = '0;   // may go metastable
(* ASYNC_REG = "TRUE" *) logic [N-1:0] sync = '0;   // samples meta one period later: clean
always_ff @(posedge clk) begin
    meta <= btn_raw;
    sync <= meta;
end
```

- `meta` may capture a doubtful value. It has **a full clock period (10 ns)** to settle before `sync` samples
  it. Only `sync` is used elsewhere: **`meta` must never drive two components** (they could read two different
  values).
- Reliability: `MTBF = e^(t_r/τ) / (T_w · f_clk · f_data)`. With the second flip-flop, `t_r` ≈ 10 ns and the
  MTBF is astronomical (far beyond the age of the universe).
- `ASYNC_REG` tells Vivado to place the two flip-flops next to each other and not to optimize them away.
- **Limitation:** a zero-delay simulator cannot reproduce metastability. In simulation the synchronizer is
  visible only through its functional effect: **2 clock periods of delay**.

![Synchronizer waveform](docs/synchronizer.png)

*Waveform of `tb_synchronizer` (Vivado simulation). The input `d` changes between two clock edges: `meta`
follows at the next edge and `q` (= `sync`) one edge later, so `q` is `d` delayed by exactly 2 clock cycles.*

## 2. Counter-based debounce

A mechanical button does not go cleanly from 0 to 1: the contact bounces for a few ms. Without a filter, one
press looks like several presses to the game.

```systemverilog
// for each button i:
if (sync[i] == button_value[i])          cnt[i] <= 0;                 // nothing new: restart the count
else if (cnt[i] == DEBOUNCE_CYCLES-1) begin                           // new level stable long enough
    button_value[i] <= sync[i];  cnt[i] <= 0;
end else                                 cnt[i] <= cnt[i] + 1;        // different level: keep counting
```

Idea: `button_value` changes only if `sync` **has stayed different for 10 ms in a row**. Every bounce that brings
`sync` back to the old value resets the counter. The filter works in both directions (press and release).

![Debounce waveform](docs/debounce.png)

*Waveform of `tb_debounce` (Vivado simulation, `DEBOUNCE_CYCLES = 8` instead of 1,000,000 so that it fits on a
screen). A change of `din` shorter than 8 cycles is ignored and `cnt` restarts; once `din` has stayed different
for 8 cycles in a row, `dout` follows. Bounces on release do not change `dout` either, because each one resets
`cnt`.*

Latency measured by `tb_buttons`: **`DEBOUNCE_CYCLES + 2` cycles** (test "latency = DB + 2"), i.e.
1,000,002 cycles ≈ 10 ms at 100 MHz. `CNT_W = $clog2(DEBOUNCE_CYCLES)` bits per counter (20 bits).

## 3. Edge detector

`button_value` stays at 1 as long as the button is held. The CPU must be interrupted **only once**:

```systemverilog
assign btn_any = |button_value;        // 1 if at least one button is pressed
always_ff @(posedge clk) btn_prev <= btn_any;
assign irq_ext = btn_any & ~btn_prev;  // 1 for ONE cycle, on the 0 -> 1 transition
```

![Edge detector waveform](docs/edge_detect.png)

*Waveform of `tb_edge_detect` (Vivado simulation). `pulse` is high for exactly one clock cycle on each rising
edge of `level`: not while `level` stays high, and not on a falling edge. Two quick presses give two pulses.*

"Any-button" semantics (taken from the Logisim design): if a 2nd button is pressed **while** the 1st is held,
`btn_any` stays at 1, so **no new IRQ** (checked by `tb_buttons`: "two buttons" and "no 2nd irq (held)"). This is a known limitation: in the VGA test below, we therefore use an
edge **per button** (`pressed = button_value & ~prev_value`).

---

## Button mapping

| Bit of `button_value` | Basys 3 button | Tetris action (C ISR) |
|---|---|---|
| 0 (0x1) | btnL | move left |
| 1 (0x2) | btnR | move right |
| 2 (0x4) | btnU | rotate (and restart on game over) |
| 3 (0x8) | btnD | move down one row |

Wiring in the top: `.btn_raw({btnD, btnU, btnR, btnL})`.

## Folder contents

One role per folder:

```
buttons/
├── README.md                   # this document
├── REPORT.md                   # synthesis / implementation report
├── rtl/                        # the design
│   ├── synchronizer.sv         # stage 1: 2 flip-flops
│   ├── debounce.sv             # stage 2: debounce counter
│   ├── edge_detect.sv          # stage 3: rising-edge detector
│   ├── buttons.sv              # assembles the 3 stages (N buttons)
│   ├── vga_timing.sv           # VGA 640x480@60 counters and syncs
│   ├── vga_matrix.sv           # draws the 10x20 grid from led_cols[319:0]
│   └── vga_buttons_test_top.sv # board-test top: grid + piece driven by the buttons
├── tb/                         # the testbenches
│   ├── tb_synchronizer.sv      # stage 1 alone (assertions + permanent property)
│   ├── tb_debounce.sv          # stage 2 alone
│   ├── tb_edge_detect.sv       # stage 3 alone
│   ├── tb_buttons.sv           # the 3 stages chained (12 tests)
│   └── tb_vga_buttons.sv       # whole test top (76 checks)
├── xdc/vga_buttons_test.xdc    # Basys 3 pins and clock
├── scripts/gen_reports.tcl     # generates the Vivado reports
├── docs/                       # waveform captures used in this README (Vivado)
│   ├── synchronizer.png
│   ├── debounce.png
│   └── edge_detect.png
└── reports/                    # Vivado reports (text)
```

## Simulation

The testbenches in `tb/` are plain SystemVerilog modules, run with the Vivado simulator (xsim):

1. Add the files of `rtl/` as *Design Sources* and one testbench of `tb/` as *Simulation Sources*.
2. *Settings > Simulation*: set that testbench as *Top module name*.
3. *Run Simulation > Run Behavioral Simulation*; the PASS or FAIL result is printed in the Tcl console, and
   the Waveform window shows the signals.

Expected results: `TB_SYNCHRONIZER`, `TB_DEBOUNCE`, `TB_EDGE_DETECT` report PASS, `BUTTONS: ALL TESTS PASS`
(12 tests, 0 errors) and `TB_VGA_BUTTONS: 76 checks, 0 errors -> PASS`.

**Waveform captures** (`docs/`): in the Waveform window, add the signals listed below, zoom on the interesting
part (*Zoom Fit* or a selection), then right-click > *Save as Image*.

| Image | Testbench | Signals to show | What to zoom on |
|---|---|---|---|
| `docs/synchronizer.png` | `tb_synchronizer` | `clk`, `d`, `dut/meta`, `q` | the first rising and falling change of `d` |
| `docs/debounce.png` | `tb_debounce` | `clk`, `din`, `dut/cnt[0]`, `dout` | the short glitch, the accepted press, the release bounces |
| `docs/edge_detect.png` | `tb_edge_detect` | `clk`, `level`, `dut/level_prev`, `pulse` | the held press, the 1-cycle press, the two quick presses |

`tb_buttons` checks, with `DEBOUNCE_CYCLES = 8`: idle value, latency = DB+2, a glitch shorter than DB is ignored
(no value change, no IRQ), bounces change nothing, a stable press is accepted, a single IRQ, two buttons at the
same time, no 2nd IRQ while a button is held, release, new press → new IRQ.

## Board test: VGA grid driven by the buttons

Same test as the grid driven by switches, but the switches are replaced by the 4 buttons (through the 3 stages
above).

1. Vivado: new RTL project, part **xc7a35tcpg236-1**.
2. Add Sources: the files of `rtl/`; Add Constraints: `xdc/vga_buttons_test.xdc`.
3. Set as top: **`vga_buttons_test_top`**. Check the pins of the xdc against the Basys 3 reference manual (they
   were written from memory of the standard Digilent file).
4. Run Synthesis → Implementation → Generate Bitstream → Program Device.

Expected behaviour:

| Action | Result |
|---|---|
| At start-up | horizontal bar of 4 cells at the top, columns 4..7 |
| Automatic fall | 1 row every 30 frames (~0.5 s), then reappears at the top |
| btnL / btnR | shift by one column, **only one** per press (even if held) |
| btnU | rotation horizontal ↔ vertical, with a correction if the piece would leave the grid |
| btnD | move down one row |
| LED 0..3 | filtered `button_value` state of each button |

**Proof that the filter works:** press btnL very quickly; the piece moves by **exactly** 1 column per press.
For comparison, set `DEBOUNCE_CYCLES = 1` on the instance: jumps of several columns should appear.


## Reuse in the CPU

In `top.sv`, the same `buttons` module is instantiated: `irq_ext` is used as the external interrupt (MEIP) and
`button_value` is read by the Tetris ISR. (To be re-checked during the board integration.)
