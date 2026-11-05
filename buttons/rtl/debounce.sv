// ============================================================================
// debounce.sv - Counter-based debounce, one counter per bit
// dout takes the level of din only after din has stayed DIFFERENT from dout for
// DEBOUNCE_CYCLES consecutive clock cycles. Any return to the old level restarts
// the count. din must already be synchronous (use synchronizer.sv before).
// Latency: DEBOUNCE_CYCLES cycles (10 ms with 1_000_000 at 100 MHz).
// ============================================================================
module debounce #(
    parameter int N = 1,
    parameter int DEBOUNCE_CYCLES = 1_000_000
)(
    input  logic         clk,
    input  logic [N-1:0] din,
    output logic [N-1:0] dout
);
    localparam int CNT_W = (DEBOUNCE_CYCLES > 1) ? $clog2(DEBOUNCE_CYCLES) : 1;

    logic [CNT_W-1:0] cnt [N];

    initial begin
        dout = '0;
        for (int i = 0; i < N; i++) cnt[i] = '0;
    end

    always_ff @(posedge clk) begin
        for (int i = 0; i < N; i++) begin
            if (din[i] == dout[i]) begin
                cnt[i] <= '0;                              // nothing new: restart
            end else if (cnt[i] == CNT_W'(DEBOUNCE_CYCLES - 1)) begin
                dout[i] <= din[i];                         // different long enough: accept
                cnt[i]  <= '0;
            end else begin
                cnt[i] <= cnt[i] + 1'b1;
            end
        end
    end
endmodule
