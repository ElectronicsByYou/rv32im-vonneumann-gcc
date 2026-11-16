// ============================================================================
// vga_timing.sv - VGA 640x480 @ 60 Hz timing generator
//
// A pixel is shown every 4 clock cycles (100 MHz / 4 = 25 MHz pixel clock).
//   Horizontal: 640 visible + 16 front porch + 96 sync + 48 back porch = 800
//   Vertical  : 480 visible + 10 front porch +  2 sync + 33 back porch = 525
// Both sync pulses are active LOW for this video mode.
// x/y are the coordinates of the current pixel; they are only meaningful
// while `active` = 1 (inside the 640x480 visible area).
// ============================================================================
module vga_timing (
    input  logic       clk,        // 100 MHz
    input  logic       rst_n,
    output logic [9:0] x,          // 0..799 (visible: 0..639)
    output logic [9:0] y,          // 0..524 (visible: 0..479)
    output logic       active,     // 1 inside the visible +area
    output logic       hsync_n,
    output logic       vsync_n,
    output logic       frame_tick  // 1-clk pulse at the start of each frame
);

    localparam int H_VISIBLE = 640, H_FP = 16, H_SYNC = 96, H_BP = 48;
    localparam int V_VISIBLE = 480, V_FP = 10, V_SYNC = 2,  V_BP = 33;
    localparam int H_TOTAL = H_VISIBLE + H_FP + H_SYNC + H_BP;   // 800
    localparam int V_TOTAL = V_VISIBLE + V_FP + V_SYNC + V_BP;   // 525

    logic [1:0] div;           // divide-by-4 counter
    logic       pix_tick;      // 1 clk out of 4
    assign pix_tick = (div == 2'd3);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            div <= '0; x <= '0; y <= '0; frame_tick <= 1'b0;
        end else begin
            div        <= div + 2'd1;     // wraps 3 -> 0 by itself (2 bits)
            frame_tick <= 1'b0;
            if (pix_tick) begin
                if (x == 10'(H_TOTAL - 1)) begin
                    x <= '0;
                    if (y == 10'(V_TOTAL - 1)) begin
                        y <= '0;
                        frame_tick <= 1'b1;
                    end else
                        y <= y + 10'd1;
                end else
                    x <= x + 10'd1;
            end
        end
    end

    assign active  = (x < 10'(H_VISIBLE)) && (y < 10'(V_VISIBLE));
    assign hsync_n = ~((x >= 10'(H_VISIBLE + H_FP)) && (x < 10'(H_VISIBLE + H_FP + H_SYNC)));
    assign vsync_n = ~((y >= 10'(V_VISIBLE + V_FP)) && (y < 10'(V_VISIBLE + V_FP + V_SYNC)));

endmodule
