// ============================================================================
// tb_vga_matrix.sv - grid drawing, checked against hand-computed pixel colours
//
// Cell (column c, row r), row 0 = bottom, 24x24 pixels, grid starts at x = 200:
//   x from 200+24c to 200+24c+22 (the 24th pixel is a black gap)
//   y from 24*(19-r) to 24*(19-r)+22
// Lit cells used here: (0,0) (9,19) (3,10) (2,5). Cell (5,2) is NOT lit (it is the
// transposed (2,5) -> catches swapped row/column).
// ============================================================================
`timescale 1ns/1ps
module tb_vga_matrix;
    logic clk = 0, rst_n = 0;
    logic [9:0] x = 0, y = 0;
    logic active = 0;
    logic [319:0] led_cols = '0;
    logic [3:0] r, g, b;
    integer errors = 0, tests = 0;

    vga_matrix dut (.*);
    always #5 clk = ~clk;

    localparam logic [11:0] GREEN = 12'h0F0, GREY = 12'h222, BLACK = 12'h000, WHITE = 12'hFFF;

    // colour code -> readable name for the log
    function automatic string colour_name(logic [11:0] c);
        case (c)
            GREEN:   return "green";
            GREY:    return "grey";
            BLACK:   return "black";
            WHITE:   return "white";
            default: return "other";
        endcase
    endfunction

    task automatic check(string name, logic [11:0] got, logic [11:0] exp);
        tests++;
        if (got !== exp) begin
            errors++;
            $display("  [FAIL] %s: got %03h (%s), expected %03h (%s)", name, got, colour_name(got), exp, colour_name(exp));
        end else
            $display("  [ OK ] %s: %03h (%s)", name, got, colour_name(got));
    endtask

    task automatic px(input integer ax, input integer ay, input logic act, input string name, input logic [11:0] exp);
        x = ax; y = ay; active = act;
        repeat (3) @(posedge clk);                 // 2 pipeline stages + 1
        #1 check($sformatf("%s (%0d,%0d)", name, ax, ay), {r, g, b}, exp);
    endtask

    initial begin
        // hand-made grid: led_cols[32*c + r]
        led_cols[32*0 + 0]  = 1'b1;
        led_cols[32*9 + 19] = 1'b1;
        led_cols[32*3 + 10] = 1'b1;
        led_cols[32*2 + 5]  = 1'b1;
        led_cols[32*4 + 25] = 1'b1;               // unused bit (row 25): must never show
        #23 rst_n = 1; @(posedge clk); #1;

        // ---- lit cells ----
        px(210, 466, 1, "cell (0,0) bottom-left lit",    GREEN);
        px(420,   5, 1, "cell (9,19) top-right lit",     GREEN);
        px(280, 225, 1, "cell (3,10) lit",               GREEN);
        px(255, 345, 1, "cell (2,5) lit",                GREEN);
        // ---- unlit cells ----
        px(330, 415, 1, "cell (5,2) unlit (not transposed)", GREY);
        px(205,   5, 1, "cell (0,19) top-left unlit",    GREY);
        px(234, 466, 1, "cell (1,0) unlit",              GREY);
        px(300, 100, 1, "cell (4,15) unlit",             GREY);
        // ---- cell edges: first/last pixel of cell (0,0), gap = 24th pixel ----
        px(200, 456, 1, "cell (0,0) first pixel",        GREEN);
        px(222, 456, 1, "cell (0,0) 23rd pixel in x",    GREEN);
        px(223, 456, 1, "cell (0,0) gap column",         BLACK);
        px(222, 478, 1, "cell (0,0) 23rd pixel in y",    GREEN);
        px(210, 479, 1, "cell (0,0) gap row",            BLACK);
        px(224, 466, 1, "next cell (1,0) first pixel",   GREY);
        // ---- grid limits and frame ----
        px(199, 100, 1, "frame left, inner pixel",       WHITE);
        px(198, 100, 1, "frame left, outer pixel",       WHITE);
        px(197, 100, 1, "left of the frame",             BLACK);
        px(440, 100, 1, "frame right, inner pixel",      WHITE);
        px(441, 100, 1, "frame right, outer pixel",      WHITE);
        px(442, 100, 1, "right of the frame",            BLACK);
        px(439,   5, 1, "last pixel of the grid (gap)",  BLACK);
        px( 50,  50, 1, "far outside",                   BLACK);
        // ---- blanking ----
        px(210, 466, 0, "lit pixel but active = 0",      BLACK);
        px(199, 100, 0, "frame position but active = 0", BLACK);
        px(700, 200, 0, "porch region",                  BLACK);

        $display("TB_VGA_MATRIX: %0d checks, %0d errors -> %s", tests, errors, errors == 0 ? "PASS" : "FAIL");
        $finish;
    end
endmodule