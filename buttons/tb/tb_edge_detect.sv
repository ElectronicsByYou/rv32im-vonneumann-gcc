// ============================================================================
// tb_edge_detect.sv - pulse = 1 for exactly one cycle on each 0->1 change of level.
// ============================================================================
`timescale 1ns/1ps
module tb_edge_detect;
    logic clk = 0, level = 0, pulse;
    int errors = 0, pulses = 0;

    edge_detect dut (.clk(clk), .level(level), .pulse(pulse));
    always #5 clk = ~clk;

    always @(posedge clk) if (pulse) pulses++;

    task automatic expect_pulses(string name, int exp);
        if (pulses !== exp) begin errors++; $display("  [FAIL] %s: %0d pulses, expected %0d", name, pulses, exp); end
        else $display("  [ OK ] %s: %0d pulses", name, pulses);
    endtask

    task automatic set_level(logic v, int cycles);   // change on negedge, hold n cycles
        @(negedge clk); level = v;
        repeat (cycles) @(posedge clk);
    endtask

    // ---- permanent properties ----
    logic level_p = 0, pulse_p = 0;
    int prop_checks = 0;
    always @(posedge clk) begin
        prop_checks++;
        // pulse is high in this cycle iff level is 1 now and was 0 at the previous edge
        assert (pulse === (level & ~level_p)) else begin errors++; $display("  [FAIL] pulse != level & ~level_prev @%0t", $time); end
        // never two pulse cycles in a row
        assert (!(pulse && pulse_p)) else begin errors++; $display("  [FAIL] 2-cycle pulse @%0t", $time); end
        level_p <= level; pulse_p <= pulse;
    end

    initial begin
        set_level(0, 3);  expect_pulses("idle: no pulse", 0);
        set_level(1, 5);  expect_pulses("rising edge: 1 pulse, even if held 5 cycles", 1);
        set_level(0, 3);  expect_pulses("falling edge: no pulse", 1);
        set_level(1, 1);  expect_pulses("1-cycle press: 1 pulse", 2);
        set_level(0, 1);
        set_level(1, 1); set_level(0, 1); set_level(1, 4);
        expect_pulses("two quick presses: 2 more pulses", 4);
        set_level(0, 3);
        $display("TB_EDGE_DETECT: %0d property checks, %0d errors -> %s", prop_checks, errors, errors ? "FAIL" : "PASS");
        $finish;
    end
endmodule
