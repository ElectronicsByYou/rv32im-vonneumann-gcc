// ============================================================================
// mini_alu_buggy.sv -- 8-bit ALU used as the tutorial's design under test (DUT).
//
// This is the BUGGY version: it contains one deliberate mistake.
// Try to find it with the tests before reading the BUG comment below.
// Same ports and same module name as mini_alu.sv, so the same tests run on both.
// It is purely combinational: no clock, no state.
//
//   op   operation   result
//   ---  ---------   -------------------------------------------------------
//   000  ADD         a + b                       (8 low bits, carry dropped)
//   001  SUB         a - b                       (8 low bits, borrow dropped)
//   010  AND         a & b
//   011  OR          a | b
//   100  XOR         a ^ b
//   101  SLT         1 if a < b as SIGNED numbers, else 0
//   110  SLL         a << b[2:0]                 (only the 3 low bits of b)
//   111  SRL         a >> b[2:0]                 (zeros shifted in)
//
//   zero = 1 when result == 0
// ============================================================================

module mini_alu (
    input  logic [7:0] a,
    input  logic [7:0] b,
    input  logic [2:0] op,
    output logic [7:0] result,
    output logic       zero
);

    localparam logic [2:0] OP_ADD = 3'b000;
    localparam logic [2:0] OP_SUB = 3'b001;
    localparam logic [2:0] OP_AND = 3'b010;
    localparam logic [2:0] OP_OR  = 3'b011;
    localparam logic [2:0] OP_XOR = 3'b100;
    localparam logic [2:0] OP_SLT = 3'b101;
    localparam logic [2:0] OP_SLL = 3'b110;
    localparam logic [2:0] OP_SRL = 3'b111;

    always_comb begin
        case (op)
            OP_ADD:  result = a + b;
            OP_SUB:  result = a - b;
            OP_AND:  result = a & b;
            OP_OR:   result = a | b;
            OP_XOR:  result = a ^ b;
            // BUG: the comparison is UNSIGNED. 0xFF (-1) is treated as 255,
            // so "-1 < 1" gives 0 instead of 1. The correct line is:
            //   OP_SLT: result = {7'b0, ($signed(a) < $signed(b))};
            OP_SLT:  result = {7'b0, (a < b)};
            OP_SLL:  result = a << b[2:0];
            OP_SRL:  result = a >> b[2:0];
            default: result = '0;
        endcase
    end

    assign zero = (result == '0);

endmodule
