// ============================================================================
// load_extender.sv — Byte/halfword extraction and extension for LB/LH/LW/LBU/LHU
//
// funct3 encoding (RV32I loads):
//   000 = LB   001 = LH   010 = LW   100 = LBU   101 = LHU
//   funct3[1:0] selects the size (byte/halfword/word)
//   funct3[2]   selects sign-extend (0) vs zero-extend (1) — irrelevant for LW
// ============================================================================

module load_extender (
    input  logic [31:0] mem_data,     // raw word read from RAM at the aligned address
    input  logic [1:0]  byte_offset,  // MAR[1:0] — which byte/halfword within that word
    input  logic [2:0]  funct3,
    output logic [31:0] load_data
);

    logic [7:0]  sel_byte;
    logic [15:0] sel_half;
    logic [31:0] byte_sext, byte_zext, half_sext, half_zext;

    assign sel_byte = mem_data[8  * byte_offset      +: 8];
    assign sel_half = mem_data[16 * byte_offset[1]   +: 16];

    assign byte_sext = {{24{sel_byte[7]}},  sel_byte};
    assign byte_zext = {24'b0, sel_byte};
    assign half_sext = {{16{sel_half[15]}}, sel_half};
    assign half_zext = {16'b0, sel_half};

    always_comb begin
        unique case (funct3)
            3'b000:  load_data = byte_sext;   // LB
            3'b001:  load_data = half_sext;   // LH
            3'b010:  load_data = mem_data;    // LW
            3'b100:  load_data = byte_zext;   // LBU
            3'b101:  load_data = half_zext;   // LHU
            default: load_data = mem_data;
        endcase
    end

endmodule