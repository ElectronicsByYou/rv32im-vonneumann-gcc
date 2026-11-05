// ============================================================================
// sign_extender.sv — Immediate extraction and sign-extension (I/S/B/U/J)
//
// Takes the raw 32-bit instruction and a format select, reassembles the
// scattered immediate bits into their logical order, then sign-extends
// (or zero-fills, for U) to a full 32-bit value — ImmExt.
//
// The bit reassembly for B and J is not arbitrary: it is chosen by the
// RISC-V spec itself to maximize shared wiring with the S and U formats
// respectively (see the detailed discussion this module is based on).
// ============================================================================

module sign_extender (
    input  logic [31:0] instr,
    input  logic [2:0]  imm_sel,
    output logic [31:0] imm_ext
);

    localparam logic [2:0] FMT_I = 3'b000;
    localparam logic [2:0] FMT_S = 3'b001;
    localparam logic [2:0] FMT_B = 3'b010;
    localparam logic [2:0] FMT_U = 3'b011;
    localparam logic [2:0] FMT_J = 3'b100;

    // Each field is reassembled once, outside the case statement — plain
    // named signals rather than inline part-selects inside the case, for
    // the same readability/tool-portability reason as in alu.sv.
    logic [31:0] imm_i, imm_s, imm_b, imm_u, imm_j;

    assign imm_i = {{20{instr[31]}}, instr[31:20]};

    assign imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};

    assign imm_b = {{19{instr[31]}}, instr[31], instr[7],
                     instr[30:25], instr[11:8], 1'b0};

    assign imm_u = {instr[31:12], 12'b0};

    assign imm_j = {{11{instr[31]}}, instr[31], instr[19:12],
                     instr[20], instr[30:21], 1'b0};

    always_comb begin
        unique case (imm_sel)
            FMT_I:   imm_ext = imm_i;
            FMT_S:   imm_ext = imm_s;
            FMT_B:   imm_ext = imm_b;
            FMT_U:   imm_ext = imm_u;
            FMT_J:   imm_ext = imm_j;
            default: imm_ext = 32'b0;
        endcase
    end

endmodule