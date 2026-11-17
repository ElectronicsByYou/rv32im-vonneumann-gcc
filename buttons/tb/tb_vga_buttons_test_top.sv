// ============================================================================
// tb_vga_buttons_test_top.sv - buttons -> piece movement, checked against hand-derived values
//
// Piece starts as a horizontal 4-wide bar: pc = 4, top row fr = 19, rot = 0.
// Limits: horizontal -> pc 0..6, fr 0..19 ; vertical (4 tall) -> pc 0..9, fr 3..19.
// Button bits as seen by the CPU: bit0 = L, bit1 = R, bit2 = U (rotate), bit3 = D.
// DEBOUNCE_CYCLES is reduced to 8 and the automatic fall never happens in this
// short simulation (FALL_FRAMES = 30 frames = 50 million clocks).
// Button changes happen at arbitrary times relative to the clock (asynchronous).
// ============================================================================
`timescale 1ns/1ps
module tb_vga_buttons_test_top;
    logic clk = 0, btnC = 1, btnU = 0, btnD = 0, btnL = 0, btnR = 0;
    logic [3:0] vgaRed, vgaGreen, vgaBlue, led;
    logic Hsync, Vsync;
    integer errors = 0, tests = 0;

    vga_buttons_test_top #(.DEBOUNCE_CYCLES(8)) dut (.*);
    always #5 clk = ~clk;

    task automatic check(string name, integer got, integer exp);
        tests++;
        if (got !== exp) begin errors++; $display("  [FAIL] %s: got %0d, expected %0d", name, got, exp); end
        else                  $display("  [ OK ] %s = %0d", name, got);
    endtask

    // press one button for `hold` clocks (asynchronous timing), then release and wait
    task automatic press(input integer which, input integer hold);
        #3;                                          // not aligned with the clock edge
        case (which) 0: btnL = 1; 1: btnR = 1; 2: btnU = 1; 3: btnD = 1; endcase
        repeat (hold) @(posedge clk);
        #2;
        case (which) 0: btnL = 0; 1: btnR = 0; 2: btnU = 0; 3: btnD = 0; endcase
        repeat (30) @(posedge clk);
    endtask

    // piece state: 3 checks (pc, fr, rot) reported on a single log line
    task automatic state(string name, integer pc, integer fr, integer rot);
        tests += 3;
        if (dut.pc !== pc || dut.fr !== fr || dut.rot !== rot) begin
            errors++;
            $display("  [FAIL] %s: got pc=%0d fr=%0d rot=%0d, expected pc=%0d fr=%0d rot=%0d",
                     name, dut.pc, dut.fr, dut.rot, pc, fr, rot);
        end else
            $display("  [ OK ] %s: pc=%0d fr=%0d rot=%0d", name, dut.pc, dut.fr, dut.rot);
    endtask

    integer i;
    initial begin
        #100 btnC = 0; repeat (10) @(posedge clk);
        state("start", 4, 19, 0);
        // horizontal bar on row 19, columns 4..7
        check("start: 4 lit cells", $countones(dut.led_cols), 4);
        check("start: cell (4,19)", dut.led_cols[32*4 + 19], 1);
        check("start: cell (7,19)", dut.led_cols[32*7 + 19], 1);
        check("start: cell (3,19) off", dut.led_cols[32*3 + 19], 0);
        check("start: cell (8,19) off", dut.led_cols[32*8 + 19], 0);

        // ---- right, with clamp at pc = 6 ----
        $display("--- right, with clamp at pc = 6 ---");
        press(1, 40); state("R", 5, 19, 0);
        press(1, 40); state("R R", 6, 19, 0);
        press(1, 40); state("R R R (clamped)", 6, 19, 0);
        // ---- left x7 down to the clamp at 0 ----
        $display("--- left x7 down to the clamp at 0 ---");
        for (i = 0; i < 7; i++) press(0, 40);
        state("L x7 (clamped)", 0, 19, 0);
        // ---- holding a button = ONE move ----
        $display("--- holding a button = ONE move ---");
        press(1, 1000); state("R held 1000 clocks", 1, 19, 0);
        // ---- a glitch shorter than the debounce time is ignored ----
        $display("--- a glitch shorter than the debounce time is ignored ---");
        press(1, 3);    state("R glitch of 3 clocks", 1, 19, 0);
        // ---- down ----
        $display("--- down ---");
        press(3, 40); state("D", 1, 18, 0);
        press(3, 40); state("D D", 1, 17, 0);
        // ---- rotate to vertical: column pc, rows fr..fr-3 ----
        $display("--- rotate to vertical: column pc, rows fr..fr-3 ---");
        press(2, 40); state("U (vertical)", 1, 17, 1);
        check("vertical: 4 lit cells", $countones(dut.led_cols), 4);
        check("vertical: cell (1,17)", dut.led_cols[32*1 + 17], 1);
        check("vertical: cell (1,14)", dut.led_cols[32*1 + 14], 1);
        check("vertical: cell (1,18) off", dut.led_cols[32*1 + 18], 0);
        check("vertical: cell (1,13) off", dut.led_cols[32*1 + 13], 0);
        check("vertical: cell (2,17) off", dut.led_cols[32*2 + 17], 0);
        // ---- vertical bar can reach column 9 ----
        $display("--- vertical bar can reach column 9 ---");
        for (i = 0; i < 9; i++) press(1, 40);
        state("R x9 vertical (clamped at 9)", 9, 17, 1);
        // ---- rotating back pushes the bar inside the grid: pc 9 -> 6 ----
        $display("--- rotating back pushes the bar inside the grid: pc 9 -> 6 ---");
        press(2, 40); state("U (horizontal, pc clamped)", 6, 17, 0);
        // ---- vertical needs fr >= 3 ----
        $display("--- vertical needs fr >= 3 ---");
        press(2, 40); state("U (vertical again)", 6, 17, 1);
        for (i = 0; i < 20; i++) press(3, 40);
        state("D x20 vertical (floor at fr=3)", 6, 3, 1);
        // ---- horizontal bar may go to row 0; rotating up from row 0 lifts it to 3 ----
        $display("--- horizontal bar may go to row 0; rotating up from row 0 lifts it to 3 ---");
        press(2, 40); state("U (horizontal at fr=3)", 6, 3, 0);
        for (i = 0; i < 5; i++) press(3, 40);
        state("D x5 horizontal (floor at fr=0)", 6, 0, 0);
        press(2, 40); state("U (vertical lifts to fr=3)", 6, 3, 1);
        // lift happens for any top row below 3: row 2 -> 3
        press(2, 40); state("U (horizontal, fr=3)", 6, 3, 0);
        press(3, 40); state("D (horizontal, fr=2)", 6, 2, 0);
        press(2, 40); state("U (vertical lifts 2 -> 3)", 6, 3, 1);

        // ---- LEDs show the debounced buttons {D,U,R,L} ----
        $display("--- LEDs show the debounced buttons {D,U,R,L} ---");
        #3 btnL = 1; repeat (30) @(posedge clk); #1; check("led with only L", led, 4'b0001); btnL = 0; repeat (30) @(posedge clk);
        #3 btnR = 1; repeat (30) @(posedge clk); #1; check("led with only R", led, 4'b0010); btnR = 0; repeat (30) @(posedge clk);
        #3 btnU = 1; repeat (30) @(posedge clk); #1; check("led with only U", led, 4'b0100); btnU = 0; repeat (30) @(posedge clk);
        #3 btnD = 1; repeat (30) @(posedge clk); #1; check("led with only D", led, 4'b1000); btnD = 0; repeat (30) @(posedge clk);
        #1 check("led all released", led, 4'b0000);

        $display("TB_VGA_BUTTONS: %0d checks, %0d errors -> %s", tests, errors, errors == 0 ? "PASS" : "FAIL");
        $finish;
    end
    initial begin #50_000_000; $display("TB_VGA_BUTTONS: TIMEOUT"); $finish; end
endmodule