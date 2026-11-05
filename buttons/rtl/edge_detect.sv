// ============================================================================
// edge_detect.sv - Rising-edge detector: pulse = level AND NOT level_prev
// pulse is high for exactly ONE clock cycle when level goes 0 -> 1.
// ============================================================================
module edge_detect (
    input  logic clk,
    input  logic level,
    output logic pulse
);
    logic level_prev = 1'b0;

    always_ff @(posedge clk) level_prev <= level;

    assign pulse = level & ~level_prev;
endmodule
