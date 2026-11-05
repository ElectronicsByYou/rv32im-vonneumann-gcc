// ============================================================================
// synchronizer.sv - 2-flip-flop synchronizer for asynchronous inputs
// q outputs the input value d two cycles later
// ============================================================================
module synchronizer #(
    parameter int N = 1 //size of the signal 
)(
    input  logic         clk,
    input  logic [N-1:0] d,
    output logic [N-1:0] q
);
    // ASYNC_REG: tells Vivado these two flip-flops form a synchronizer. It places them
    // next to each other (short wire = more time for meta to settle before sync samples it)
    // and never merges, duplicates or removes them.
    (* ASYNC_REG = "TRUE" *) logic [N-1:0] meta = '0;   // may go metastable, never used elsewhere
    (* ASYNC_REG = "TRUE" *) logic [N-1:0] sync = '0;   // clean copy, one clock later

    always_ff @(posedge clk) begin
        meta <= d;
        sync <= meta;
    end

    assign q = sync;
endmodule
