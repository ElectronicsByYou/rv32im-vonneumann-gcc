# buttons/ — buttons and VGA grid: modules, testbenches and board test

This folder contains everything needed to read the 4 Basys 3 game buttons and to display the 10 x 20 Tetris
grid on a VGA screen, **without the CPU**. Each module has its own testbench; one last testbench checks all the
modules working together. A demo of the design running on a Basys 3 board is available on YouTube: [board demo video](https://youtu.be/9VmqxnZ4VIM).

```
 btnL/R/U/D ─► [ buttons ] ─► button_value ─► piece logic ─► led_cols ─► [ vga_matrix ] ─► R, G, B
                synchronizer                  (test top)                       ▲
                debounce                                                       │
                edge_detect ─► irq_ext                  [ vga_timing ] ── x, y, active ──► Hsync, Vsync
```

| Part | Modules | Testbenches |
|---|---|---|
| [A. Buttons](#a-buttons) | `synchronizer`, `debounce`, `edge_detect`, `buttons` | `tb_synchronizer`, `tb_debounce`, `tb_edge_detect`, `tb_buttons` |
| [B. VGA](#b-vga) | `vga_timing`, `vga_matrix` | `tb_vga_timing`, `tb_vga_matrix` |
| [C. Everything together](#c-everything-together) | `vga_buttons_test_top` | `tb_vga_buttons_test_top` |

Each testbench combines hand-written expected values (immediate assertions) and, where useful, a *permanent
property* checked at every clock (a small reference model written in the testbench).

---

## A. Buttons

A pushbutton is asynchronous to the clock and bounces for a few ms. Three stages turn it into a signal the CPU can
use:

| Stage | Problem solved | Mechanism | Cost |
|---|---|---|---|
| 1. Synchronizer | The button is not synchronous to the clock → **metastability** | 2 flip-flops in series (`meta`, `sync`) | 2 cycles of latency |
| 2. Debounce | The contact **bounces** for a few ms (0 1 0 1 0 1…) | Counter: a new level is accepted only if it stays stable for `DEBOUNCE_CYCLES` cycles | 10 ms of latency |
| 3. Edge detector | A press lasts ~200 ms = 20 million cycles, but we want **one** event | `irq_ext = btn_any & ~btn_prev` | 1 flip-flop |

`buttons.sv` assembles the three stages for `N = 4` buttons (`DEBOUNCE_CYCLES = 1_000_000` = 10 ms at 100 MHz).

### A.1 `synchronizer` — `tb_synchronizer`

If the input changes **inside the setup/hold window** of a flip-flop, its output can stay between 0 and 1
(**metastability**) and then fall randomly to 0 or 1. The intermediate state resolves like `e^(t/τ)`.

```systemverilog
(* ASYNC_REG = "TRUE" *) logic [N-1:0] meta = '0;   // may go metastable
(* ASYNC_REG = "TRUE" *) logic [N-1:0] sync = '0;   // samples meta one period later: clean
always_ff @(posedge clk) begin
    meta <= btn_raw;
    sync <= meta;
end
```

- `meta` has **a full clock period (10 ns)** to settle before `sync` samples it. Only `sync` is used elsewhere:
  `meta` must never drive two components.
- `MTBF = e^(t_r/τ) / (T_w · f_clk · f_data)`: with the second flip-flop it is astronomical.
- `ASYNC_REG` tells Vivado to place the two flip-flops next to each other and not to optimize them away.
- **Limitation:** a zero-delay simulator cannot reproduce metastability; in simulation the synchronizer is visible
  only through its functional effect: **2 clock periods of delay**.

`tb_synchronizer` checks that the output is the input delayed by exactly 2 clocks (assertions + permanent
property).

**Test results** (`TB_SYNCHRONIZER: 12 property checks, 0 errors -> PASS`)

| Check | Result |
|---|---|
| Value after reset is 0 | PASS |
| Rising `d`: `q` still 0 after 1 clock edge (only `meta` changed) | PASS |
| Rising `d`: `q` = 1 after 2 clock edges | PASS |
| Falling `d`: `q` still 1 after 1 edge, 0 after 2 edges | PASS |
| A 1-cycle pulse on `d` comes out as a 1-cycle pulse, 2 cycles later | PASS |
| *Permanent property, every clock (12 edges):* `q` = `d` as it was 2 edges earlier | PASS |

![Synchronizer waveform](docs/synchronizer.png)

*`tb_synchronizer`: the input `d` changes between two clock edges; `meta` follows at the next edge and `q`
(= `sync`) one edge later.*

### A.2 `debounce` — `tb_debounce`

```systemverilog
// for each button i:
if (sync[i] == button_value[i])          cnt[i] <= 0;                 // nothing new: restart the count
else if (cnt[i] == DEBOUNCE_CYCLES-1) begin                           // new level stable long enough
    button_value[i] <= sync[i];  cnt[i] <= 0;
end else                                 cnt[i] <= cnt[i] + 1;        // different level: keep counting
```

`button_value` changes only if the input **has stayed different for 10 ms in a row**; every bounce that brings
it back to the old value resets the counter. It works in both directions (press and release). There is **one
counter per button**, so two buttons are filtered independently. Latency: `DEBOUNCE_CYCLES + 2` cycles in total
(with the synchronizer) = 1,000,002 cycles ≈ 10 ms.

`tb_debounce` (run with `DEBOUNCE_CYCLES = 8`): a glitch shorter than 8 cycles is ignored, a stable change is
accepted after exactly 8 cycles, bounces on release change nothing, and a reference model checks the output at
every clock (89 property checks).

**Test results** (`TB_DEBOUNCE: 89 property checks, 0 errors -> PASS`, `DEBOUNCE_CYCLES = 8`)

| Check | Result |
|---|---|
| Value after reset is 0 | PASS |
| `din` high for 7 cycles (DB-1): `dout` not yet 1 | PASS |
| Glitch of 7 cycles then back to 0: ignored | PASS |
| `din` high for 8 cycles (DB): `dout` = 1 | PASS |
| Bounces on release (never 8 cycles in a row): `dout` stays 1 | PASS |
| Clean release of 8 cycles: `dout` = 0 | PASS |
| Long press (24 cycles) stays 1, long release stays 0 | PASS |
| *Permanent property, every clock (89 edges):* `dout` changes exactly on the clock where `din` has been different for DB consecutive cycles, and never otherwise | PASS |

![Debounce waveform](docs/debounce.png)

*`tb_debounce` (`DEBOUNCE_CYCLES = 8` to fit on screen): a short change of `din` is ignored and `cnt` restarts;
after 8 stable cycles `dout` follows.*

### A.3 `edge_detect` — `tb_edge_detect`

`button_value` stays at 1 while the button is held. The CPU must be interrupted **only once**:

```systemverilog
assign btn_any = |button_value;        // 1 if at least one button is pressed
always_ff @(posedge clk) btn_prev <= btn_any;
assign irq_ext = btn_any & ~btn_prev;  // 1 for ONE cycle, on the 0 -> 1 transition
```

`tb_edge_detect` checks: exactly one pulse per rising edge, none while the level stays high, none on a falling
edge, two quick presses give two pulses (23 property checks).

**Test results** (`TB_EDGE_DETECT: 23 property checks, 0 errors -> PASS`)

| Check | Result |
|---|---|
| Idle (`level` = 0): 0 pulses | PASS |
| Rising edge held 5 cycles: 1 pulse | PASS |
| Falling edge: no new pulse | PASS |
| 1-cycle press: 1 pulse | PASS |
| Two quick presses: 2 more pulses (4 in total) | PASS |
| *Permanent property, every clock (23 edges):* `pulse` = `level & ~level_prev` | PASS |
| *Permanent property, every clock:* never two pulse cycles in a row | PASS |

![Edge detector waveform](docs/edge_detect.png)

*`tb_edge_detect`: `pulse` is high for exactly one clock cycle on each rising edge of `level`.*

**"Any-button" semantics** (from the Logisim design): if a 2nd button is pressed while the 1st is held, `btn_any`
stays at 1, so **no new IRQ**. The VGA test (part C) therefore uses an edge **per button**
(`pressed = button_value & ~prev_value`).

### A.4 `buttons` (the 3 stages chained) — `tb_buttons`

`tb_buttons` checks the whole chain with `DEBOUNCE_CYCLES = 8` (12 tests): idle value, latency = DB + 2, a glitch
shorter than DB is ignored (no value change, no IRQ), bounces change nothing, a stable press is accepted, a single
IRQ, two buttons at the same time, no 2nd IRQ while a button is held, release, new press → new IRQ.

**Test results** (`BUTTONS: ALL TESTS PASS`, 12 tests, 0 errors, `DEBOUNCE_CYCLES = 8`)

| Check | Result |
|---|---|
| Idle: `button_value` = 0 | PASS |
| Latency from `btn_raw` to `button_value` = DB + 2 = 10 cycles | PASS |
| 3-cycle glitch: `button_value` stays 0 and no IRQ | PASS (2 checks) |
| Bouncing press (on/off/on): still 0 | PASS |
| Stable press accepted, exactly one IRQ | PASS (2 checks) |
| 2nd button pressed while the 1st is held: value `0110`, no 2nd IRQ | PASS (2 checks) |
| Release of everything: `button_value` = 0 | PASS |
| New press: value `1000` and a 2nd IRQ | PASS (2 checks) |

![Buttons waveform](docs/buttons.png)

*`tb_buttons`: a bouncing press on `btn_raw`; `button_value` rises once the signal has been stable long enough and
`irq_ext` pulses once.*

**Button mapping**

| Bit of `button_value` | Basys 3 button | Tetris action (C ISR) |
|---|---|---|
| 0 (0x1) | btnL | move left |
| 1 (0x2) | btnR | move right |
| 2 (0x4) | btnU | rotate (and restart on game over) |
| 3 (0x8) | btnD | move down one row |

Wiring in the top: `.btn_raw({btnD, btnU, btnR, btnL})`.

---

## B. VGA

### B.1 `vga_timing` — `tb_vga_timing`

A VGA screen needs no data link: the FPGA sends one colour per pixel, line after line, with two synchronization
pulses, at a rhythm the monitor expects (640x480 @ 60 Hz). One pixel lasts **4 clocks** of 100 MHz (a 25 MHz
enable, not a generated clock).

| | Visible | Front porch | Sync (active low) | Back porch | Total |
|---|---|---|---|---|---|
| Horizontal (pixels) | 640 | 16 | 96 | 48 | 800 |
| Vertical (lines) | 480 | 10 | 2 | 33 | 525 |

`tb_vga_timing` simulates two full frames and compares with hand-computed values: line = 3200 clocks, Hsync low =
384, frame = 1,680,000, Vsync low = 6400, 1,228,800 visible clocks per frame, one 1-clock `frame_tick` per frame,
and the property `active ⇔ (x < 640 && y < 480)` at every clock (13 checks).

**Test results** (`TB_VGA_TIMING: 13 checks, 0 errors -> PASS`, two frames simulated)

| Check | Expected | Result |
|---|---|---|
| `x`, `y` = 0 and both syncs high in reset | 0, 0, 1, 1 (4 checks) | PASS |
| Hsync period, on every line | 3200 clocks | PASS |
| Hsync low width, on every line | 384 clocks | PASS |
| Number of Hsync periods measured | >= 1049 | PASS |
| Vsync period | 1,680,000 clocks | PASS |
| Vsync low width | 6400 clocks | PASS |
| Visible clocks in one frame (frame_tick to frame_tick) | 1,228,800 | PASS |
| `frame_tick` pulses over 2 frames | 2 | PASS |
| `frame_tick` never wider than 1 clock | 0 violations | PASS |
| *Property, every clock:* `active` = (`x` < 640 and `y` < 480), `x` <= 799, `y` <= 524 | 0 violations | PASS |

![VGA timing waveform](docs/vga_timing.png)

*`tb_vga_timing`, zoom on one line: `x` advances every 4 clocks, `active` falls at `x = 640` and `hsync_n` is low
for 96 pixels (384 clocks).*

### B.2 `vga_matrix` — `tb_vga_matrix`

Draws the grid from `led_cols[319:0]` (10 columns x 32 bits, bit `r` of column `c` = cell (c, r), row 0 = bottom).
Each cell is 24 x 24 pixels, the grid starts at x = 200 (`CELL = 24`, `BOARD_X = 200`), 12-bit colour (4 bits
per channel through the Basys 3 resistor DAC). Outside `active` the colour is black.

`tb_vga_matrix` checks hand-computed pixel colours for lit cells at the corners and inside the grid, the black
gap between cells, the unlit transposed cell (catches swapped row/column), and black outside the visible area
(25 checks).

**Test results** (`TB_VGA_MATRIX: 25 checks, 0 errors -> PASS`, colour read 3 clocks after each pixel)

| Group | Checks | Result |
|---|---|---|
| Lit cells (0,0), (9,19), (3,10), (2,5) are green | 4 | PASS |
| Unlit cells are dark grey, including (5,2), the transpose of the lit (2,5) | 4 | PASS |
| Edges of cell (0,0): first pixel, 23rd pixel in x and y are green; the 24th pixel (gap) is black; next cell starts grey | 6 | PASS |
| Frame: white at x = 198, 199, 440, 441; black at 197, 442, at the last grid pixel and far outside | 8 | PASS |
| Blanking (`active` = 0): lit pixel, frame position and porch region are black | 3 | PASS |

![vga_matrix grid](docs/vga_matrix_grid.png)

*Frame drawn by `vga_matrix` for the grid of `tb_vga_matrix`: green = lit cell, grey = unlit cell.
Lit: (0,0), (9,19), (3,10), (2,5). Cell (5,2), the transpose of (2,5), must stay unlit
(it catches a swapped row/column).*


---

## C. Everything together

### `vga_buttons_test_top` — `tb_vga_buttons_test_top`

Test top without the CPU: a 4-cell bar (the "I piece") is drawn on the grid with `vga_matrix`, falls one row every
`FALL_FRAMES` frames (`frame_tick` from `vga_timing`) and is moved with the 4 buttons, which go through the same
`buttons` module as the CPU design.

`tb_vga_buttons_test_top` (76 checks, `DEBOUNCE_CYCLES = 8`) checks the piece state against hand-derived values:
start position (columns 4..7, top row), one move per press even if the button is held, limits of the grid for
both orientations, rotation with correction at the borders, move down, and `led[3:0]` = debounced buttons.
Button changes happen at arbitrary times relative to the clock.

**Test results** (`TB_VGA_BUTTONS: 76 checks, 0 errors -> PASS`, `DEBOUNCE_CYCLES = 8`, presses at arbitrary times)

| Scenario | Checks | Result |
|---|---|---|
| Start: `pc` = 4, `fr` = 19, horizontal; 4 lit cells, (4,19) and (7,19) on, (3,19) and (8,19) off | 8 | PASS |
| Right x3: 5, 6, then clamped at 6 | 9 | PASS |
| Left x7: clamped at column 0 | 3 | PASS |
| Button held 1000 clocks: only ONE move | 3 | PASS |
| Glitch of 3 clocks (< DB): ignored | 3 | PASS |
| Down x2: rows 18, 17 | 6 | PASS |
| Rotate to vertical: 4 cells in column 1 (rows 17..14), neighbours off | 9 | PASS |
| Vertical bar reaches column 9 | 3 | PASS |
| Rotate back: `pc` corrected 9 -> 6; rotate to vertical again | 6 | PASS |
| Vertical floor: `fr` stops at 3 after 20 downs | 3 | PASS |
| Horizontal floor at row 0; rotating from rows 0, 2 lifts the bar to `fr` = 3 | 18 | PASS |
| `led[3:0]` shows each debounced button alone, then all released | 5 | PASS |





### Board test (Basys 3)

**Demo video:** [Buttons and VGA grid running on a Basys 3](https://youtu.be/9VmqxnZ4VIM)

1. Vivado: new RTL project, part **xc7a35tcpg236-1**.
2. Add Sources: the files of `rtl/`; Add Constraints: `xdc/vga_buttons_test.xdc`.
3. Set as top: **`vga_buttons_test_top`**. Check the pins of the xdc against the Basys 3 reference manual.
4. Run Synthesis → Implementation → Generate Bitstream → Program Device.

| Action | Result |
|---|---|
| At start-up | horizontal bar of 4 cells at the top, columns 4..7 |
| Automatic fall | 1 row every 30 frames (~0.5 s), then reappears at the top |
| btnL / btnR | shift by one column, **only one** per press (even if held) |
| btnU | rotation horizontal ↔ vertical, with a correction if the piece would leave the grid |
| btnD | move down one row |
| LED 0..3 | filtered `button_value` state of each button |

**Proof that the filter works:** press btnL very quickly; the piece moves by exactly 1 column per press. With
`DEBOUNCE_CYCLES = 1` on the instance, jumps of several columns should appear.

---

## Running the simulations

The testbenches are plain SystemVerilog modules, run with the Vivado simulator (xsim):

1. Add the files of `rtl/` as *Design Sources* and one testbench of `tb/` as *Simulation Sources*.
2. *Settings > Simulation*: set that testbench as *Top module name*.
3. *Run Simulation > Run Behavioral Simulation*; the PASS/FAIL line is printed in the Tcl console.

| Testbench | Expected last line |
|---|---|
| `tb_synchronizer` | `TB_SYNCHRONIZER: ... PASS` |
| `tb_debounce` | `TB_DEBOUNCE: 89 property checks ... PASS` |
| `tb_edge_detect` | `TB_EDGE_DETECT: 23 property checks ... PASS` |
| `tb_buttons` | `BUTTONS: ALL TESTS PASS` |
| `tb_vga_timing` | `TB_VGA_TIMING: 13 checks, 0 errors -> PASS` (two frames: slow in xsim) |
| `tb_vga_matrix` | `TB_VGA_MATRIX: 25 checks, 0 errors -> PASS` |
| `tb_vga_buttons_test_top` | `TB_VGA_BUTTONS: 76 checks, 0 errors -> PASS` |

**Waveform captures** (`docs/`): add the signals below to the Waveform window *before* running (or use Restart +
Run All), zoom on the part described (*Zoom Fit* or a selection), then right-click > *Save as Image*.

| Image | Testbench | Signals to show | What to zoom on |
|---|---|---|---|
| `synchronizer.png` | `tb_synchronizer` | `clk`, `d`, `dut/meta`, `q` | first rising and falling change of `d` |
| `debounce.png` | `tb_debounce` | `clk`, `din`, `dut/cnt[0]`, `dout` | the short glitch, the accepted press, the release bounces |
| `edge_detect.png` | `tb_edge_detect` | `clk`, `level`, `dut/level_prev`, `pulse` | held press, 1-cycle press, two quick presses |
| `buttons.png` | `tb_buttons` | `clk`, `btn_raw`, `dut/u_sync/sync`, `button_value`, `irq_ext` | one bouncing press until the IRQ pulse |
| `vga_timing.png` | `tb_vga_timing` | `clk`, `x`, `active`, `hsync_n` | one line around the Hsync pulse (first ~35 µs) |
| `vga_matrix.png` | `tb_vga_matrix` | `x`, `y`, `active`, `r`, `g`, `b` | a lit cell, then the gap, then `active = 0` |
| `vga_buttons_test_top.png` | `tb_vga_buttons_test_top` | `clk`, `btnL`, `dut/button_value`, `dut/pc` | one press of btnL and the resulting move |

## Folder contents

```
buttons/
├── README.md                        # this document
├── REPORT.md                        # synthesis / implementation report
├── rtl/
│   ├── synchronizer.sv              # A.1: 2 flip-flops
│   ├── debounce.sv                  # A.2: debounce counters
│   ├── edge_detect.sv               # A.3: rising-edge detector
│   ├── buttons.sv                   # A.4: assembles the 3 stages (N buttons)
│   ├── vga_timing.sv                # B.1: VGA 640x480@60 counters and syncs
│   ├── vga_matrix.sv                # B.2: draws the 10x20 grid from led_cols[319:0]
│   └── vga_buttons_test_top.sv      # C: board-test top
├── tb/
│   ├── tb_synchronizer.sv
│   ├── tb_debounce.sv
│   ├── tb_edge_detect.sv
│   ├── tb_buttons.sv
│   ├── tb_vga_timing.sv
│   ├── tb_vga_matrix.sv
│   └── tb_vga_buttons_test_top.sv
├── xdc/vga_buttons_test.xdc         # Basys 3 pins and clock
├── scripts/gen_reports.tcl          # generates the Vivado reports
├── docs/                            # waveform captures used in this README (Vivado)
└── reports/                         # Vivado reports (text)
```

## Reuse in the CPU

In `top.sv`, the same `buttons` module is instantiated: `irq_ext` is the external interrupt (MEIP) and
`button_value` is read by the Tetris ISR; `vga_timing` and `vga_matrix` display the CPU's `led_cols`. (To be
re-checked during the board integration.)

## Synthesis and implementation results

Resource usage, timing (WNS/WHS), clocking, CDC and DRC results for `vga_buttons_test_top` on the xc7a35t are
analysed in **[REPORT.md](REPORT.md)**.