// ============================================================================
// tb_synchronizer.sv - q must be d delayed by exactly 2 clock cycles.
// Inputs change on the falling edge (away from the rising edge = no race).
// Note: a zero-delay simulator cannot show metastability, only the 2-cycle delay.
// ============================================================================
`timescale 1ns/1ps
module tb_synchronizer;
    logic clk = 0, d = 0, q;
    int errors = 0;

    synchronizer #(.N(1)) dut (.clk(clk), .d(d), .q(q));
    always #5 clk = ~clk;

    task automatic expect_q(string name, logic exp);
        if (q !== exp) begin errors++; $display("  [FAIL] %s: q=%0b expected %0b @%0t", name, q, exp, $time); end
        else $display("  [ OK ] %s: q=%0b", name, q);
    endtask

    // ---- permanent property: q(now) == d as it was 2 rising edges ago ----
    logic d_p1 = 0, d_p2 = 0;          // d seen at the previous edges (own reference model)
    int   prop_checks = 0;
    always @(posedge clk) begin
        // here q holds the value from before this edge = d sampled 2 edges ago
        prop_checks++;
        assert (q === d_p2) else begin errors++; $display("  [FAIL] property: q=%0b, d 2 edges ago=%0b @%0t", q, d_p2, $time); end
        d_p2 <= d_p1;
        d_p1 <= d;
    end

    initial begin
        @(negedge clk);
        expect_q("reset value", 0);
        d = 1;                                  // set between edges
        @(posedge clk); #1; expect_q("after 1 edge: still 0 (meta only)", 0);
        @(posedge clk); #1; expect_q("after 2 edges: 1", 1);
        @(negedge clk); d = 0;
        @(posedge clk); #1; expect_q("fall, after 1 edge: still 1", 1);
        @(posedge clk); #1; expect_q("fall, after 2 edges: 0", 0);
        // 1-cycle pulse on d must come out as a 1-cycle pulse, 2 cycles later
        @(negedge clk); d = 1;
        @(negedge clk); d = 0;
        @(posedge clk); #1; expect_q("pulse: edge 2 after start", 1);
        @(posedge clk); #1; expect_q("pulse: back to 0", 0);
        repeat (4) @(posedge clk);
        $display("TB_SYNCHRONIZER: %0d property checks, %0d errors -> %s", prop_checks, errors, errors ? "FAIL" : "PASS");
        $finish;
    end
endmodule
