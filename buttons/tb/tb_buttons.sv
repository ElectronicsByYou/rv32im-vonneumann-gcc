// ============================================================================
// tb_buttons.sv - Self-checking testbench for buttons.sv (small debounce)
// ============================================================================
`timescale 1ns/1ps

module tb_buttons;
    localparam int DB = 8;              // debounce cycles for the test

    logic       clk = 0;
    logic [3:0] btn_raw = '0;
    logic [3:0] button_value;
    logic       irq_ext;

    int errors = 0, tests = 0;
    int irq_count = 0;

    buttons #(.N(4), .DEBOUNCE_CYCLES(DB)) dut (.*);
    always #5 clk = ~clk;

    always @(posedge clk) if (irq_ext) irq_count++;

    task automatic check(string name, logic [31:0] got, logic [31:0] exp);
        tests++;
        if (got !== exp) begin
            errors++;
            $display("  [FAIL] %-24s got %0d, expected %0d", name, got, exp);
        end else
            $display("  [ OK ] %-24s -> %0d", name, got);
    endtask

    task automatic wait_clks(int n);
        repeat (n) @(posedge clk);
        #1;
    endtask

    initial begin
        $display("=== tb_buttons: starting ===");
        wait_clks(5);
        check("idle value", button_value, 0);

        // Exact latency: 2 synchronizer cycles + DB debounce cycles
        begin
            int n;
            n = 0;
            btn_raw = 4'b0010;
            while (button_value == 0 && n < 100) begin @(posedge clk); #1; n++; end
            check("latency = DB + 2", n, DB + 2);
            btn_raw = 4'b0000; wait_clks(DB + 6);
            irq_count = 0;                 // this first press is not part of the later checks
        end

        // A short glitch (3 cycles < DB) must be ignored entirely
        btn_raw = 4'b0001; wait_clks(3); btn_raw = 4'b0000; wait_clks(20);
        check("glitch ignored", button_value, 0);
        check("glitch: no irq", irq_count, 0);

        // A bouncing press: on/off/on, then stable
        btn_raw = 4'b0100; wait_clks(2);
        btn_raw = 4'b0000; wait_clks(2);
        btn_raw = 4'b0100; wait_clks(2);
        btn_raw = 4'b0000; wait_clks(1);
        check("bounce: still 0", button_value, 0);
        btn_raw = 4'b0100; wait_clks(DB + 6);
        check("stable press accepted", button_value, 4'b0100);
        check("exactly one irq", irq_count, 1);

        // A second button while the first is held: value changes, NO new irq
        btn_raw = 4'b0110; wait_clks(DB + 6);
        check("two buttons", button_value, 4'b0110);
        check("no 2nd irq (held)", irq_count, 1);

        // Release everything
        btn_raw = 4'b0000; wait_clks(DB + 6);
        check("released", button_value, 0);

        // New press -> new irq
        btn_raw = 4'b1000; wait_clks(DB + 6);
        check("new press value", button_value, 4'b1000);
        check("second irq", irq_count, 2);

        $display("=== %0d tests, %0d errors ===", tests, errors);
        if (errors == 0) $display(">>> BUTTONS: ALL TESTS PASS <<<");
        else             $display(">>> BUTTONS: FAILURES <<<");
        $finish;
    end
endmodule
