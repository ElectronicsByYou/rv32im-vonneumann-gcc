// ============================================================================
// vga_matrix_test_top.sv - Basys 3 test of the Tetris display WITHOUT the CPU
//
// A "fake CPU" fills led_cols: a small fixed stack at the bottom and a 2x2 block
// that falls one row every 30 frames (2 rows per second), then restarts at the top.
// sw[3:0] choose the column of the falling block (0..8). btnC = reset.
// ============================================================================
module vga_matrix_test_top (
    input  logic       clk,
    input  logic       btnC,
    input  logic [3:0] sw,
    output logic [3:0] vgaRed,
    output logic [3:0] vgaGreen,
    output logic [3:0] vgaBlue,
    output logic       Hsync,
    output logic       Vsync
);

    logic rst_n;
    assign rst_n = ~btnC;

    logic [9:0] x, y;
    logic       active, frame_tick;

    vga_timing u_timing (
        .clk(clk), .rst_n(rst_n), .x(x), .y(y), .active(active),
        .hsync_n(Hsync), .vsync_n(Vsync), .frame_tick(frame_tick)
    );

    // ---------------- fake CPU: falling 2x2 block ----------------
    logic [5:0] frame_cnt;                          // counts frames 0..29
    logic [4:0] fall_row;                           // row of the TOP of the block (19 down to 1)

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            frame_cnt <= '0; fall_row <= 5'd19;
        end else if (frame_tick) begin
            if (frame_cnt == 6'd29) begin
                frame_cnt <= '0;
                fall_row  <= (fall_row == 5'd1) ? 5'd19 : fall_row - 5'd1;
            end else
                frame_cnt <= frame_cnt + 6'd1;
        end
    end

    logic [3:0] piece_col;
    assign piece_col = (sw > 4'd8) ? 4'd8 : sw;     // block covers columns piece_col and piece_col+1

    // Fixed stack, written as rows from the bottom (row 0 first), column 0 on the left
    localparam logic [9:0] STACK_R0 = 10'b1111011111;
    localparam logic [9:0] STACK_R1 = 10'b1110011111;
    localparam logic [9:0] STACK_R2 = 10'b0110001101;
    localparam logic [9:0] STACK_R3 = 10'b0100000100;

    logic [319:0] led_cols;
    always_comb begin
        for (int c = 0; c < 10; c++) begin
            led_cols[32*c +: 32] = '0;
            led_cols[32*c + 0] = STACK_R0[9 - c];
            led_cols[32*c + 1] = STACK_R1[9 - c];
            led_cols[32*c + 2] = STACK_R2[9 - c];
            led_cols[32*c + 3] = STACK_R3[9 - c];
            if (c == int'(piece_col) || c == int'(piece_col) + 1) begin
                led_cols[32*c + int'(fall_row)]     = 1'b1;
                led_cols[32*c + int'(fall_row) - 1] = 1'b1;
            end
        end
    end

    vga_matrix u_matrix (
        .clk(clk), .rst_n(rst_n), .x(x), .y(y), .active(active), .led_cols(led_cols),
        .r(vgaRed), .g(vgaGreen), .b(vgaBlue)
    );

endmodule
