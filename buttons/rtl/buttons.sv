// ============================================================================
// buttons.sv - Button conditioning: synchronizer -> debounce -> edge detector
//   btn_raw -> synchronizer -> debounce -> button_value -> (|) -> edge_detect -> irq_ext
// irq_ext = 1-cycle pulse when ANY button goes from "none pressed" to "at least one"
// (same as the Logisim design). Total latency: DEBOUNCE_CYCLES + 2 cycles.
// ============================================================================
module buttons #(
    parameter int N = 4,
    parameter int DEBOUNCE_CYCLES = 1_000_000   // 10 ms at 100 MHz
)(
    input  logic         clk,
    input  logic [N-1:0] btn_raw,
    output logic [N-1:0] button_value,
    output logic         irq_ext
);
    logic [N-1:0] btn_sync;

    synchronizer #(.N(N)) u_sync (.clk(clk), .d(btn_raw), .q(btn_sync));

    debounce #(.N(N), .DEBOUNCE_CYCLES(DEBOUNCE_CYCLES))
        u_db (.clk(clk), .din(btn_sync), .dout(button_value));

    edge_detect u_edge (.clk(clk), .level(|button_value), .pulse(irq_ext)); // |button_value  ≡  button_value[3] | button_value[2] | button_value[1] | button_value[0]
endmodule
