// ============================================================================
// store_merger.sv — Byte/halfword merge for SB/SH/SW
//
// funct3 encoding (RV32I stores): 00 = SB, 01 = SH, 10 = SW
// Builds a per-byte write mask from size + offset, then merges store_data
// into mem_data one lane at a time — untouched bytes pass mem_data through
// unchanged, exactly like the original Logisim StoreMerger.
// ============================================================================

module store_merger (
    input  logic [31:0] mem_data,     // current word already in RAM
    input  logic [31:0] store_data,   // register value to write (rs2)
    input  logic [1:0]  byte_offset,  // MAR[1:0]
    input  logic [1:0]  funct3,       // size only (00=SB, 01=SH, 10=SW)
    output logic [31:0] merged_data
);

    localparam logic [1:0] SZ_BYTE = 2'b00;
    localparam logic [1:0] SZ_HALF = 2'b01;
    localparam logic [1:0] SZ_WORD = 2'b10;

    logic [3:0] byte_we;   // one write-enable bit per byte lane

    always_comb begin
        unique case (funct3)
            SZ_BYTE: byte_we = 4'b0001 << byte_offset;
            SZ_HALF: byte_we = byte_offset[1] ? 4'b1100 : 4'b0011;
            SZ_WORD: byte_we = 4'b1111;
            default: byte_we = 4'b0000;
        endcase
    end

    // Which byte of store_data feeds each lane, if that lane is enabled.
    // Crucial point: SB always sources store_data[7:0], whichever lane it
    // lands in — the byte to store never "moves" inside the register, only
    // its destination in memory does. SH works the same way one level up:
    // it always sources store_data[15:0], split into its two constituent
    // bytes, regardless of whether that halfword lands in lanes {0,1} or
    // {2,3}. Only SW routes each lane from its own matching source byte.
    logic [7:0] src0, src1, src2, src3;

    always_comb begin
        unique case (funct3)
            SZ_BYTE: begin
                src0 = store_data[7:0];
                src1 = store_data[7:0];
                src2 = store_data[7:0];
                src3 = store_data[7:0];
            end
            SZ_HALF: begin
                src0 = store_data[7:0];
                src1 = store_data[15:8];
                src2 = store_data[7:0];
                src3 = store_data[15:8];
            end
            default: begin // SZ_WORD
                src0 = store_data[7:0];
                src1 = store_data[15:8];
                src2 = store_data[23:16];
                src3 = store_data[31:24];
            end
        endcase
    end

    assign merged_data[7:0]   = byte_we[0] ? src0 : mem_data[7:0];
    assign merged_data[15:8]  = byte_we[1] ? src1 : mem_data[15:8];
    assign merged_data[23:16] = byte_we[2] ? src2 : mem_data[23:16];
    assign merged_data[31:24] = byte_we[3] ? src3 : mem_data[31:24];

endmodule