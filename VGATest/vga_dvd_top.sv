// ============================================================================
// vga_dvd_top.sv - Basys 3 top: bouncing logo on the VGA output (no CPU)
//   btnC = reset. Sources: vga_timing, vga_dvd_logo, logo_rom, this file + xdc/vga_dvd.xdc
// ============================================================================
module vga_dvd_top (
    input  logic       clk,
    input  logic       btnC,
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

    logic [12:0] rom_addr;                       // 7 column bits + 6 row bits
    logic        logo_bit;

    logo_rom u_rom (.addr(rom_addr), .data(logo_bit));   // bitmap stored as a constant

    vga_dvd_logo u_logo (
        .clk(clk), .rst_n(rst_n), .x(x), .y(y), .active(active),
        .frame_tick(frame_tick), .rom_addr(rom_addr), .logo_bit(logo_bit),
        .r(vgaRed), .g(vgaGreen), .b(vgaBlue)
    );

endmodule
