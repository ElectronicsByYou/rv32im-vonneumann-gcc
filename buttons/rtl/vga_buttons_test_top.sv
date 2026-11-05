// ============================================================================
// vga_buttons_test_top.sv - Basys 3 test of the 4 game buttons + the Tetris grid (no CPU)
//
// A 4-cell bar ("I piece") is drawn on the 10 x 20 grid. It falls one row every
// FALL_FRAMES video frames and is moved with the buttons, exactly as the Tetris
// program does (same bit order as the CPU's button register, MMIO 0x10000):
//   bit0 = btnL : move left        bit1 = btnR : move right
//   bit2 = btnU : rotate           bit3 = btnD : move down one row
// Each press does ONE action (holding a button does not repeat). The buttons go
// through the same synchronizer + debounce module as the CPU design (buttons.sv).
// led[3:0] show the debounced buttons {D, U, R, L}. btnC = reset.
// If two buttons are pressed in the same clock cycle only the first one in the list
// above acts (irrelevant for human presses).
// ============================================================================
module vga_buttons_test_top #(
    parameter int DEBOUNCE_CYCLES = 1_000_000,       // 10 ms at 100 MHz
    parameter int FALL_FRAMES     = 30               // frames between two automatic falls
) (
    input  logic       clk,
    input  logic       btnC,
    input  logic       btnU,
    input  logic       btnD,
    input  logic       btnL,
    input  logic       btnR,
    output logic [3:0] vgaRed,
    output logic [3:0] vgaGreen,
    output logic [3:0] vgaBlue,
    output logic       Hsync,
    output logic       Vsync,
    output logic [3:0] led
);

    logic rst_n;
    assign rst_n = ~btnC;

    // ---------------- video timing ----------------
    logic [9:0] x, y;
    logic       active, frame_tick;

    vga_timing u_timing (
        .clk(clk), .rst_n(rst_n), .x(x), .y(y), .active(active),
        .hsync_n(Hsync), .vsync_n(Vsync), .frame_tick(frame_tick)
    );

    // ---------------- buttons: same order as the CPU's button register ----------------
    logic [3:0] button_value;                         // {D, U, R, L} = bits 3..0
    logic       irq_unused;

    buttons #(.N(4), .DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_buttons (
        .clk(clk), .btn_raw({btnD, btnU, btnR, btnL}),
        .button_value(button_value), .irq_ext(irq_unused)
    );
    assign led = button_value;

    // one-clock pulse when a debounced button goes from released to pressed
    logic [3:0] prev_value, pressed;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) prev_value <= '0;
        else        prev_value <= button_value;
    end
    assign pressed = button_value & ~prev_value;

    // ---------------- piece state ----------------
    logic [3:0] pc;                                   // left column of the piece
    logic [4:0] fr;                                   // row of the TOP of the piece
    logic       rot;                                  // 0 = horizontal bar, 1 = vertical bar
    logic [5:0] frame_cnt;

    // limits of the CURRENT orientation
    logic [3:0] max_pc;                               // rightmost allowed pc
    logic [4:0] min_fr;                               // lowest allowed top row
    assign max_pc = rot ? 4'd9 : 4'd6;                // horizontal bar is 4 wide
    assign min_fr = rot ? 5'd3 : 5'd0;                // vertical bar is 4 tall

    logic fall_now;
    assign fall_now = frame_tick && (frame_cnt == 6'(FALL_FRAMES - 1));

    logic [3:0] pc_n;
    logic [4:0] fr_n;
    logic       rot_n;

    always_comb begin
        pc_n = pc;  fr_n = fr;  rot_n = rot;
        if (pressed[0]) begin                         // left
            if (pc != 4'd0) pc_n = pc - 4'd1;
        end else if (pressed[1]) begin                // right
            if (pc < max_pc) pc_n = pc + 4'd1;
        end else if (pressed[2]) begin                // rotate, then keep the piece inside the grid
            rot_n = ~rot;
            if (rot) begin                            // becoming horizontal: needs pc <= 6
                if (pc > 4'd6) pc_n = 4'd6;
            end else begin                            // becoming vertical: needs top row >= 3
                if (fr < 5'd3) fr_n = 5'd3;
            end
        end else if (pressed[3]) begin                // down
            if (fr > min_fr) fr_n = fr - 5'd1;
        end
        if (fall_now) begin                           // automatic fall; restart at the top
            if (fr_n > (rot_n ? 5'd3 : 5'd0)) fr_n = fr_n - 5'd1;
            else                              fr_n = 5'd19;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc <= 4'd4; fr <= 5'd19; rot <= 1'b0; frame_cnt <= '0;
        end else begin
            pc <= pc_n;  fr <= fr_n;  rot <= rot_n;
            if (frame_tick)
                frame_cnt <= (frame_cnt == 6'(FALL_FRAMES - 1)) ? 6'd0 : frame_cnt + 6'd1;
        end
    end

    // ---------------- grid contents: led_cols[32*column + row] ----------------
    logic [319:0] led_cols;
    always_comb begin
        led_cols = '0;
        for (int c = 0; c < 10; c++) begin
            if (!rot) begin                           // horizontal: row fr, columns pc..pc+3
                if (c >= int'(pc) && c < int'(pc) + 4)
                    led_cols[32*c + int'(fr)] = 1'b1;
            end else begin                            // vertical: column pc, rows fr..fr-3
                if (c == int'(pc)) begin
                    led_cols[32*c + int'(fr)]     = 1'b1;
                    led_cols[32*c + int'(fr) - 1] = 1'b1;
                    led_cols[32*c + int'(fr) - 2] = 1'b1;
                    led_cols[32*c + int'(fr) - 3] = 1'b1;
                end
            end
        end
    end

    vga_matrix u_matrix (
        .clk(clk), .rst_n(rst_n), .x(x), .y(y), .active(active), .led_cols(led_cols),
        .r(vgaRed), .g(vgaGreen), .b(vgaBlue)
    );

endmodule
