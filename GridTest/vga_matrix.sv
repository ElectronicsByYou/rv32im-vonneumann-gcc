// ============================================================================
// vga_matrix.sv - draws the 10 x 20 game grid from led_cols on the VGA screen
//
// Input format (same as the CPU's LED matrix registers):
//   led_cols[319:0] = 10 columns of 32 bits, column c = led_cols[32*c +: 32]
//   cell (column c, row r) = led_cols[32*c + r]
//   row 0 = BOTTOM of the grid, row 19 = TOP (the Tetris spawns pieces at row 19
//   and makes them fall by decreasing the row). Bits 31..20 of a column are unused.
//   1 = lit cell, 0 = unlit cell.
//
// Screen layout (640x480): cells are 24x24 pixels -> grid = 240 x 480 pixels,
// centred horizontally (x from 200 to 439), full height (y from 0 to 479).
// A white 2-pixel frame is drawn on each side of the grid. Each cell keeps a
// 1-pixel black gap on its right and bottom sides so cells are distinguishable.
// Colours: lit = green, unlit = dark grey, outside = black.
//
// Two register stages (2 clocks of latency, much less than the 4 clocks of one
// pixel) keep the divisions and the 320-to-1 selection fast enough at 100 MHz.
// ============================================================================
module vga_matrix (
    input  logic         clk,
    input  logic         rst_n,
    input  logic [9:0]   x,
    input  logic [9:0]   y,
    input  logic         active,
    input  logic [319:0] led_cols,
    output logic [3:0]   r,
    output logic [3:0]   g,
    output logic [3:0]   b
);

    localparam int CELL    = 24;
    localparam int BOARD_X = 200;                     // left edge of the grid
    localparam int BOARD_W = 10 * CELL;               // 240
    localparam int ROWS    = 20;

    // ---------------- stage 1: which cell is this pixel in? ----------------
    logic [9:0] bx;                                   // x relative to the grid
    assign bx = x - 10'(BOARD_X);                     // meaningful only inside the grid

    logic       s1_in_board, s1_frame, s1_gap;
    logic [3:0] s1_col;                               // 0..9
    logic [4:0] s1_row;                               // 0..19 (0 = bottom)

    logic [9:0] row_from_top;
    assign row_from_top = y / 10'(CELL);              // 0..19 for y < 480

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1_in_board <= 1'b0; s1_frame <= 1'b0; s1_gap <= 1'b0;
            s1_col <= '0;        s1_row <= '0;
        end else begin
            s1_in_board <= active && (x >= 10'(BOARD_X)) && (x < 10'(BOARD_X + BOARD_W));
            s1_frame    <= active && (((x >= 10'(BOARD_X - 2)) && (x < 10'(BOARD_X)))
                                  ||  ((x >= 10'(BOARD_X + BOARD_W)) && (x < 10'(BOARD_X + BOARD_W + 2))));
            s1_gap      <= ((bx % 10'(CELL)) == 10'(CELL - 1)) || ((y % 10'(CELL)) == 10'(CELL - 1));
            s1_col      <= 4'(bx / 10'(CELL));
            s1_row      <= 5'(ROWS - 1) - 5'(row_from_top);     // screen top = row 19
        end
    end

    // ---------------- stage 2: read the bit, choose the colour ----------------
    logic lit;
    assign lit = s1_in_board && led_cols[{s1_col, s1_row}];    // index = 32*col + row

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            r <= 4'h0; g <= 4'h0; b <= 4'h0;
        end else if (s1_frame) begin
            {r, g, b} <= 12'hFFF;                              // white frame
        end else if (!s1_in_board || s1_gap) begin
            {r, g, b} <= 12'h000;                              // outside the grid / cell gap
        end else if (lit) begin
            {r, g, b} <= 12'h0F0;                              // lit cell
        end else begin
            {r, g, b} <= 12'h222;                              // unlit cell
        end
    end

endmodule
