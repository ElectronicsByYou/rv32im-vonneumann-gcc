// ============================================================================
// ram.sv — Synchronous single-port RAM (64 KB, word-addressed)
//
// Architectural difference from the Logisim RAM: this RAM has a ONE-CYCLE
// READ LATENCY, matching FPGA block RAM behavior (the Logisim RAM was an
// asynchronous-read memory). dout only reflects a given address the cycle
// AFTER that address was presented.
//
// Coding style: the classic Xilinx "NO_CHANGE" BRAM template - dout is only
// updated on cycles where we = 0. This sidesteps the read-during-write
// ambiguity (behavior can differ between simulators and synthesis tools),
// which is safe here since the datapath never reads and writes in the
// same cycle.
//
// Consequence for the FSM: a wait state follows each state that uses the
// RAM (Fetch -> Fetch_wait, Memory -> Mem_wait), so instructions take up
// to 7 cycles instead of 5. A store is a read-modify-write: the old word
// is read in Memory, merged in Mem_wait, and written at the end of Mem_wait.
// ============================================================================

module ram #(
    parameter int ADDR_WIDTH = 14,   // 16K words = 64 KB
    parameter int DATA_WIDTH = 32
)(
    input  logic                  clk,
    input  logic                  we,     // write enable
    input  logic [ADDR_WIDTH-1:0] addr,   // word address (byte address >> 2)
    input  logic [DATA_WIDTH-1:0] din,
    output logic [DATA_WIDTH-1:0] dout
);

    logic [DATA_WIDTH-1:0] mem [0:(1<<ADDR_WIDTH)-1];

    always_ff @(posedge clk) begin : read_write
        if (we) begin
            mem[addr] <= din;
        end else begin
            dout <= mem[addr];   // read is registered: 1-cycle latency
        end
    end

endmodule