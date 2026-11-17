// ============================================================================
// tb_vga_timing.sv - VGA 640x480@60 timing, checked against hand-computed values
//
// A pixel lasts 4 clocks (100 MHz / 4 = 25 MHz). Expected, in 100 MHz clocks:
//   line            = 800 px x 4        = 3200
//   Hsync low       =  96 px x 4        =  384
//   frame           = 525 lines x 3200  = 1_680_000
//   Vsync low       =   2 lines x 3200  =    6400
//   visible clocks  = 640 x 4 per line, 480 lines = 1_228_800 per frame
//   frame_tick      = exactly 1 pulse per frame, 1 clock wide
// Two full frames are simulated. Permanent properties are checked on every clock:
// active <=> (x < 640 && y < 480), x <= 799, y <= 524.
// ============================================================================
`timescale 1ns/1ps
module tb_vga_timing;
    logic clk = 0;                      // 100 MHz clock (toggled below)
    logic rst_n = 0;                    // active-low reset, released after the idle-value checks
    logic [9:0] x, y;                   // pixel counters driven by the DUT
    logic active, hsync_n, vsync_n, frame_tick;   // DUT outputs: visible area, syncs, frame pulse
    integer errors = 0;                 // number of failed checks
    integer tests  = 0;                 // number of checks performed

    vga_timing dut (.*);
    always #5 clk = ~clk;

    task automatic check(string name, integer got, integer exp);
        tests++;
        if (got !== exp) begin errors++; $display("  [FAIL] %-48s got %0d, expected %0d", name, got, exp); end
        else                  $display("  [ OK ] %-48s = %0d", name, got);
    endtask

    // ---- permanent properties, every clock ----
    
    integer prop_fail   = 0;            // number of clock cycles where a property was violated
    integer prop_cycles = 0;            // number of clock cycles on which the properties were evaluated
    always @(posedge clk) if (rst_n) begin
        prop_cycles++;
        if (active !== ((x < 640) && (y < 480))) prop_fail++;
        if (x > 799 || y > 524)                  prop_fail++;
    end

    // ---- measurements (all counted in 100 MHz clock cycles) ----

    integer cyc = 0;                    // clocks elapsed since reset release (the time base)
    integer h_fall_prev = -1;           // value of cyc at the last Hsync falling edge (-1 = none yet)
    integer v_fall_prev = -1;           // value of cyc at the last Vsync falling edge (-1 = none yet)
    integer h_periods     = 0;          // number of complete Hsync periods measured
    integer h_period_bad  = 0;          // Hsync periods that were not exactly 3200 clocks
    integer h_low_bad     = 0;          // Hsync low pulses that were not exactly 384 clocks
    integer v_period_val  = 0;          // last measured Vsync period (expected 1_680_000)
    integer v_low_val     = 0;          // last measured Vsync low width (expected 6400)
    integer active_clks   = 0;          // running count of clocks where active = 1
    integer snap1 = 0, snap2 = 0;       // active_clks at the 1st and 2nd frame_tick:
                                        //   snap2 - snap1 = visible clocks in exactly one frame
    integer ticks         = 0;          // number of frame_tick pulses seen
    integer tick_wide_bad = 0;          // frame_tick pulses longer than 1 clock

    // previous-cycle copies of the DUT outputs, used to detect edges (q = "delayed by one clock")
    logic h_q  = 1;                     // hsync_n one clock ago (idle level = 1)
    logic v_q  = 1;                     // vsync_n one clock ago (idle level = 1)
    logic ft_q = 0;                     // frame_tick one clock ago

    always @(posedge clk) if (rst_n) begin
        cyc <= cyc + 1;
        h_q <= hsync_n; v_q <= vsync_n; ft_q <= frame_tick;
        if (active) active_clks <= active_clks + 1;
        if (frame_tick) begin
            ticks <= ticks + 1;
            if (ticks == 0) snap1 <= active_clks;
            if (ticks == 1) snap2 <= active_clks;
        end
        if (frame_tick && ft_q) tick_wide_bad <= tick_wide_bad + 1;
        if (h_q && !hsync_n) begin                       // Hsync falling edge
            if (h_fall_prev >= 0) begin
                h_periods <= h_periods + 1;
                if (cyc - h_fall_prev != 3200) h_period_bad <= h_period_bad + 1;
            end
            h_fall_prev <= cyc;
        end
        if (!h_q && hsync_n) begin                       // Hsync rising edge
            if (cyc - h_fall_prev != 384) h_low_bad <= h_low_bad + 1;
        end
        if (v_q && !vsync_n) begin                       // Vsync falling edge
            if (v_fall_prev >= 0) v_period_val = cyc - v_fall_prev;
            v_fall_prev <= cyc;
        end
        if (!v_q && vsync_n) v_low_val = cyc - v_fall_prev;
    end

    initial begin
        // reset: outputs must be at their idle values
        repeat (5) @(posedge clk);
        #1 check("x in reset", x, 0);
        check("y in reset", y, 0);
        check("hsync idle high", hsync_n, 1);
        check("vsync idle high", vsync_n, 1);
        rst_n = 1;

        repeat (2 * 1_680_000 + 200) @(posedge clk);     // two frames (+ margin)
        #1;
        $display("  [info] Hsync periods measured: %0d", h_periods);
        check("Hsync period always 3200 clocks (bad count)", h_period_bad, 0);
        check("Hsync low always 384 clocks (bad count)", h_low_bad, 0);
        check("number of Hsync periods measured >= 1049", h_periods >= 1049, 1);
        check("Vsync period (clocks)", v_period_val, 1_680_000);
        check("Vsync low width (clocks)", v_low_val, 6400);
        check("visible clocks in one frame (tick to tick)", snap2 - snap1, 1_228_800);
        check("frame_tick count over 2 frames", ticks, 2);
        check("frame_tick 1 clock wide (bad count)", tick_wide_bad, 0);
        $display("  [info] properties evaluated on %0d clock cycles", prop_cycles);
        check("permanent properties (violations)", prop_fail, 0);

        $display("TB_VGA_TIMING: %0d checks, %0d errors -> %s", tests, errors, errors == 0 ? "PASS" : "FAIL");
        $finish;
    end
endmodule