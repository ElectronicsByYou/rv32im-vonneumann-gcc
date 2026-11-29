// ============================================================================
// tb_alu.sv — Self-checking, WIDTH-parameterized testbench for alu.sv
//
// All test vectors are expressed relative to WIDTH (all-ones, sign bit,
// decimal casts via WIDTH'(n)...) rather than hardcoded 32-bit literals,
// so this same file stays correct if WIDTH is overridden at elaboration.
//
// One known limit, documented rather than hidden: alu.sv hardcodes the
// shift amount to 5 bits (logic [4:0] shamt = b[4:0];) regardless of
// WIDTH — correct for RV32 (this project's actual target), but it would
// need widening to 6 bits for a hypothetical RV64 adaptation. The
// shamt-masking test below is therefore written to stay valid at any
// WIDTH under the CURRENT alu.sv, not to prove RV64-readiness.
// ============================================================================
`timescale 1ns/1ps

module tb_alu #(
    parameter int WIDTH = 32
);

    localparam logic [3:0] ALU_ADD    = 4'b0000;
    localparam logic [3:0] ALU_SUB    = 4'b0001;
    localparam logic [3:0] ALU_AND    = 4'b0010;
    localparam logic [3:0] ALU_OR     = 4'b0011;
    localparam logic [3:0] ALU_XOR    = 4'b0100;
    localparam logic [3:0] ALU_SLL    = 4'b0101;
    localparam logic [3:0] ALU_SRL    = 4'b0110;
    localparam logic [3:0] ALU_SRA    = 4'b0111;
    localparam logic [3:0] ALU_SLT    = 4'b1000;
    localparam logic [3:0] ALU_SLTU   = 4'b1001;
    localparam logic [3:0] ALU_MUL    = 4'b1010;
    localparam logic [3:0] ALU_MULH   = 4'b1011;
    localparam logic [3:0] ALU_MULHSU = 4'b1100;
    localparam logic [3:0] ALU_MULHU  = 4'b1101;

    // Width-relative building blocks, reused across tests below
    localparam logic [WIDTH-1:0] ALL_ONES = {WIDTH{1'b1}};                   // -1
    localparam logic [WIDTH-1:0] MIN_NEG  = {1'b1, {(WIDTH-1){1'b0}}};       // most negative value
    localparam logic [WIDTH-1:0] MAX_POS  = {1'b0, {(WIDTH-1){1'b1}}};       // most positive value
    localparam logic [WIDTH-1:0] PAT_A    = {(WIDTH/4){4'b1100}};           // alternating nibble pattern
    localparam logic [WIDTH-1:0] PAT_B    = {(WIDTH/4){4'b1010}};

    logic [WIDTH-1:0] a, b, result;
    logic [3:0]       alu_op;
    logic             zero;

    int errors = 0, tests = 0;

    alu #(.WIDTH(WIDTH)) dut (.a(a), .b(b), .alu_op(alu_op), .result(result), .zero(zero));

    task automatic check(string name, logic [WIDTH-1:0] exp);
        tests++;
        #1;
        if (result !== exp) begin
            errors++;
            $display("  [FAIL] %-12s a=%0h b=%0h -> got %0h, expected %0h",
                      name, a, b, result, exp);
        end else begin
            $display("  [ OK ] %-12s a=%0h b=%0h -> %0h", name, a, b, result);
        end
    endtask

    initial begin
        $display("=== tb_alu: starting (WIDTH=%0d) ===", WIDTH);

        // ADD, including wraparound (all-ones + 1 = 0, true at any width)
        a = WIDTH'(5);  b = WIDTH'(3); alu_op = ALU_ADD; check("ADD", WIDTH'(8));
        a = ALL_ONES;   b = WIDTH'(1); alu_op = ALU_ADD; check("ADD_wrap",'0);

        // SUB, including a negative result. Expected values are written as
        // literals: WIDTH'(7), and WIDTH'(-7) which the simulator truncates
        // or sign-extends to the right bit pattern at any WIDTH.
        a = WIDTH'(10); b = WIDTH'(3);  alu_op = ALU_SUB; check("SUB", WIDTH'(7));
        a = WIDTH'(3);  b = WIDTH'(10); alu_op = ALU_SUB; check("SUB_neg", WIDTH'(-7));
        a = WIDTH'(42); b = WIDTH'(42); alu_op = ALU_SUB; check("SUB_zero",'0);

        // Bitwise logic. Per nibble, a=1100 and b=1010 cover all four input
        // combinations (a,b) = (1,1) (1,0) (0,1) (0,0), i.e. the full truth
        // table of each gate. Expected values are written by hand from that
        // truth table, not recomputed with the same operators as the RTL.
        a = PAT_A; b = PAT_B; alu_op = ALU_AND; check("AND", {(WIDTH/4){4'b1000}});
        a = PAT_A; b = PAT_B; alu_op = ALU_OR;  check("OR",  {(WIDTH/4){4'b1110}});
        a = PAT_A; b = PAT_B; alu_op = ALU_XOR; check("XOR", {(WIDTH/4){4'b0110}});

        // Shifts. Expected values are bit patterns built by hand from the
        // DEFINITION of each shift (what ends up where), never recomputed
        // with <<, >> or >>> — otherwise the test would just compare the
        // RTL formula with itself and share any mistake made in it.
        //   a = 1000...0 (sign bit only), shifted by 4:
        //     SRL -> 0000 1000...0      (zeros enter on the left)
        //     SRA -> 1111 1000...0      (copies of the sign bit enter)
        // Shifts — shamt stays 5 bits regardless of WIDTH in the current
        // alu.sv (see header note), so this test is deliberately written
        // against that fixed 5-bit mask rather than against WIDTH.
        a = WIDTH'(1);  b = WIDTH'(4);   alu_op = ALU_SLL;  check("SLL", WIDTH'(16));
        // b = 1...1 00100 : upper bits all 1 (must be ignored), low 5 bits = 4
        a = WIDTH'(1); b = {{(WIDTH-5){1'b1}}, 5'd4};   alu_op = ALU_SLL;   check("SLL_mask5", WIDTH'(16));
        a = MIN_NEG;   b = WIDTH'(4);   alu_op = ALU_SRL;   check("SRL", {4'b0000, 1'b1, {(WIDTH-5){1'b0}}});
        a = MIN_NEG;   b = WIDTH'(4);   alu_op = ALU_SRA;   check("SRA", {5'b11111, {(WIDTH-5){1'b0}}});
        a = MAX_POS;   b = WIDTH'(4);   alu_op = ALU_SRA;   check("SRA_pos", {5'b00000, {(WIDTH-5){1'b1}}});

        // Signed vs unsigned comparisons — the classic pitfall
        a = ALL_ONES;   b = WIDTH'(1);  alu_op = ALU_SLT;   check("SLT(-1<1)", WIDTH'(1));
        a = ALL_ONES;   b = WIDTH'(1);  alu_op = ALU_SLTU;  check("SLTU(big<1)",'0);
        a = WIDTH'(5);  b = WIDTH'(0) - WIDTH'(5);  alu_op = ALU_SLT;   check("SLT(5<-5)", '0);


        // Multiplication — MUL keeps the low WIDTH bits of the product
        a = WIDTH'(6); b = WIDTH'(7); alu_op = ALU_MUL; check("MUL", WIDTH'(42));

        // MULH: -1 * -1 = 1 (2*WIDTH bits), high half = 0
        a = ALL_ONES; b = ALL_ONES; alu_op = ALU_MULH; check("MULH(-1*-1)", '0);

        // MULH: two large negatives -> a non-trivial high half.
        // a = -2, b = 2^(WIDTH-2) -> signed product = -2^(WIDTH-1)
        // whose top WIDTH bits (of the 2*WIDTH result) are all 1s.
        a = ALL_ONES - WIDTH'(1);           // -2
        b = {1'b0, 1'b1, {(WIDTH-2){1'b0}}}; // 2^(WIDTH-2)
        alu_op = ALU_MULH; check("MULH_neg", ALL_ONES);

        // MULHU: two max-unsigned values -> high half = all-ones minus one
        a = ALL_ONES; b = ALL_ONES; alu_op = ALU_MULHU; check("MULHU", {{(WIDTH-1){1'b1}}, 1'b0});

        // MULHSU: a = -1 (signed), b = all-ones (as unsigned, i.e. 2^WIDTH-1)
        // product = -(2^WIDTH - 1) -> top WIDTH bits = all-ones
        a = ALL_ONES; b = ALL_ONES; alu_op = ALU_MULHSU; check("MULHSU", ALL_ONES);

        // Zero flag
        a = WIDTH'(7); b = WIDTH'(7); alu_op = ALU_SUB; #1;
        tests++;
        if (zero !== 1'b1) begin
            errors++;
            $display("  [FAIL] zero_flag: expected 1, got %0d", zero);
        end else begin
            $display("  [ OK ] zero_flag (SUB equal -> 1)");
        end

        $display("=== tb_alu: %0d tests, %0d error(s) (WIDTH=%0d) ===", tests, errors, WIDTH);
        if (errors == 0) $display(">>> ALU: ALL TESTS PASS <<<");
        else              $display(">>> ALU: FAILURE — see details above <<<");

        $finish;
    end

endmodule
