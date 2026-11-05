// ============================================================================
// tb_debounce.sv - debounce.sv alone, DB = 8 cycles. Expected values from the spec:
//   dout follows din only after din has been different for exactly DB cycles.
// ============================================================================
`timescale 1ns/1ps
module tb_debounce;
    localparam int DB = 8;
    logic clk = 0, din = 0, dout;
    int errors = 0;

    debounce #(.N(1), .DEBOUNCE_CYCLES(DB)) dut (.clk(clk), .din(din), .dout(dout));
    always #5 clk = ~clk;

    task automatic expect_dout(string name, logic exp);
        if (dout !== exp) begin errors++; $display("  [FAIL] %s: dout=%0b expected %0b @%0t", name, dout, exp, $time); end
        else $display("  [ OK ] %s: dout=%0b", name, dout);
    endtask

    // din held for n rising edges then checked right after the last of them
    task automatic hold(logic v, int n);
        @(negedge clk); din = v;
        repeat (n) @(posedge clk);
        #1;
    endtask

    // ---- permanent property (reference model of the spec) ----
    // run = number of consecutive rising edges where din != dout (what the counter sees).
    // dout must change right after the edge where run reaches DB, and ONLY then.
    int  run = 0, prop_checks = 0;
    bit  exp_change = 0;
    logic dout_k = 0;
    always @(posedge clk) begin
        prop_checks++;
        assert ((dout !== dout_k) === exp_change) else begin
            errors++; $display("  [FAIL] property: dout change=%0b, expected %0b @%0t", (dout !== dout_k), exp_change, $time);
        end
        if (dout !== dout_k) run = 0;                // accepted: counter restarts (like cnt <= 0)
        run        = (din !== dout) ? run + 1 : 0;
        exp_change = (run == DB);
        dout_k     = dout;
    end

    initial begin
        @(negedge clk);
        expect_dout("reset value", 0);

        hold(1, DB-1);   expect_dout("DB-1 cycles: not yet", 0);
        hold(0, 3);      expect_dout("glitch of DB-1 cycles ignored", 0);

        hold(1, DB);     expect_dout("DB cycles: accepted", 1);

        // bounces on release: never DB cycles in a row
        hold(0, 3); hold(1, 2); hold(0, DB-1); hold(1, 1);
        expect_dout("release bounces: still 1", 1);
        hold(0, DB);     expect_dout("clean release: 0", 0);

        // long press stays 1, long release stays 0
        hold(1, 3*DB);   expect_dout("long press: 1", 1);
        hold(0, 3*DB);   expect_dout("long release: 0", 0);

        $display("TB_DEBOUNCE: %0d property checks, %0d errors -> %s", prop_checks, errors, errors ? "FAIL" : "PASS");
        $finish;
    end
endmodule
