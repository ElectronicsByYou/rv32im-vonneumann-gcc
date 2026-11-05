// ============================================================================
// vga_dvd_logo.sv - bouncing logo that changes colour on every collision
//
// * The logo is a 1-bit-per-pixel bitmap (2^LOGO_W_BITS x 2^LOGO_H_BITS) read
//   through the rom_addr / logo_bit ports (ROM made by tools/png2mem.py): 1 = logo pixel, 0 = black.
// * Once per video frame (frame_tick) the logo moves 1 pixel in x and in y and
//   bounces on the screen borders. Each bounce selects the next colour.
// * For every pixel (x, y) sent to the screen we check if it falls inside the
//   logo box; if so, we read the bitmap bit at {row, column} and show either
//   the current colour (bit = 1) or black (bit = 0).
// Output colours are registered (1 clock of latency, far less than the 4 clocks
// that one pixel lasts), which keeps the combinational path short at 100 MHz.
// ============================================================================
module vga_dvd_logo #(
    parameter int    LOGO_W_BITS = 7,            // logo width  = 2**7 = 128
    parameter int    LOGO_H_BITS = 6,            // logo height = 2**6 =  64
    parameter int    SCREEN_W    = 640,
    parameter int    SCREEN_H    = 480,
    parameter int    START_X     = 64,
    parameter int    START_Y     = 32
) (
    input  logic       clk,
    input  logic       rst_n,
    input  logic [9:0] x,                        // current pixel (from vga_timing)
    input  logic [9:0] y,
    input  logic       active,                   // 1 inside the visible area
    input  logic       frame_tick,               // 1 clock pulse per video frame
    // bitmap ROM (external): address = {row, column}, data = 1 for a logo pixel
    output logic [LOGO_H_BITS+LOGO_W_BITS-1:0] rom_addr,
    input  logic       logo_bit,
    output logic [3:0] r,
    output logic [3:0] g,
    output logic [3:0] b
);

    localparam int LOGO_W = 1 << LOGO_W_BITS;
    localparam int LOGO_H = 1 << LOGO_H_BITS;
    localparam int MAX_X  = SCREEN_W - LOGO_W;   // largest legal top-left x
    localparam int MAX_Y  = SCREEN_H - LOGO_H;

    // ---------------- position, direction, colour ----------------
    logic [9:0] pos_x, pos_y;                    // top-left corner of the logo box
    logic       dir_x, dir_y;                    // 0 = increasing, 1 = decreasing
    logic [2:0] color_idx;

    logic [9:0] next_x, next_y;
    logic       next_dx, next_dy, hit_x, hit_y;

    // Next position, computed from the current one. A "hit" happens in the frame
    // where the logo ARRIVES on a border; it turns around in that same frame.
    always_comb begin
        next_x = pos_x;  next_dx = dir_x;  hit_x = 1'b0;
        if (!dir_x) begin
            if (pos_x + 10'd1 >= 10'(MAX_X)) begin
                next_x = 10'(MAX_X); next_dx = 1'b1; hit_x = 1'b1;
            end else
                next_x = pos_x + 10'd1;
        end else begin
            if (pos_x <= 10'd1) begin
                next_x = 10'd0; next_dx = 1'b0; hit_x = 1'b1;
            end else
                next_x = pos_x - 10'd1;
        end

        next_y = pos_y;  next_dy = dir_y;  hit_y = 1'b0;
        if (!dir_y) begin
            if (pos_y + 10'd1 >= 10'(MAX_Y)) begin
                next_y = 10'(MAX_Y); next_dy = 1'b1; hit_y = 1'b1;
            end else
                next_y = pos_y + 10'd1;
        end else begin
            if (pos_y <= 10'd1) begin
                next_y = 10'd0; next_dy = 1'b0; hit_y = 1'b1;
            end else
                next_y = pos_y - 10'd1;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pos_x <= 10'(START_X); pos_y <= 10'(START_Y);
            dir_x <= 1'b0;         dir_y <= 1'b0;
            color_idx <= 3'd0;
        end else if (frame_tick) begin
            pos_x <= next_x;  pos_y <= next_y;
            dir_x <= next_dx; dir_y <= next_dy;
            if (hit_x || hit_y)                  // one colour change even for a corner hit
                color_idx <= color_idx + 3'd1;   // wraps 7 -> 0 by itself
        end
    end

    // ---------------- colour palette (never black: black = background) ----------------
    logic [11:0] logo_color;                     // {R,G,B}, 4 bits each
    always_comb begin
        unique case (color_idx)
            3'd0:    logo_color = 12'hF00;       // red
            3'd1:    logo_color = 12'h0F0;       // green
            3'd2:    logo_color = 12'h00F;       // blue
            3'd3:    logo_color = 12'hFF0;       // yellow
            3'd4:    logo_color = 12'hF0F;       // magenta
            3'd5:    logo_color = 12'h0FF;       // cyan
            3'd6:    logo_color = 12'hF80;       // orange
            default: logo_color = 12'hFFF;       // white
        endcase
    end

    // ---------------- is the current pixel inside the logo box? ----------------
    logic [LOGO_W_BITS-1:0] lx;                  // pixel position INSIDE the logo
    logic [LOGO_H_BITS-1:0] ly;
    logic       in_box;

    // Only the low bits of (x - pos_x) are needed: inside the box the result is < 128 (or 64),
    // and the low bits of a subtraction depend only on the low bits of its operands.
    assign lx       = x[LOGO_W_BITS-1:0] - pos_x[LOGO_W_BITS-1:0];   // meaningful when in_box = 1
    assign ly       = y[LOGO_H_BITS-1:0] - pos_y[LOGO_H_BITS-1:0];
    assign in_box   = active && (x >= pos_x) && (x < pos_x + 10'(LOGO_W))
                             && (y >= pos_y) && (y < pos_y + 10'(LOGO_H));
    assign rom_addr = {ly, lx};                  // row, column: no multiplier

    // ---------------- registered output colour ----------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            r <= 4'h0; g <= 4'h0; b <= 4'h0;
        end else if (in_box && logo_bit) begin
            {r, g, b} <= logo_color;
        end else begin
            {r, g, b} <= 12'h000;                // background and blanking: black
        end
    end

endmodule
