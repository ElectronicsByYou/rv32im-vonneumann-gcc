// ============================================================================
// alu.sv — Arithmetic and Logic Unit (RV32IM)
//
// Behavioral port of the ALU designed under Logisim Evolution.
// Combines the 10 base operations (R/I types) + a direct pass-through of
// operand B (used for LUI) + the 4 multiplication operations from the
// M extension — exactly the same scope as the original datapath's ALU
// component (11 base operations + 4 M operations).
//
// Purely combinational: no clock, no internal state.
// ============================================================================
 
 module alu #(
    parameter int WIDTH = 32
 ) (
    input logic [WIDTH-1:0] a,  //operand A (SA of register file,rs1)
    input logic [WIDTH-1:0] b,  //operand B (SB of register file,rs2)
    input logic [3:0] alu_op,   //op selection (0000 for add, 0001 for sub, etc)
    output logic [WIDTH-1:0] result,    //ALUResult
    output logic zero   //Zero Flag=(result==0), used for branch_taken

 );

    //Operation codes set as localparam
    localparam logic [3:0] ALU_ADD = 4'b0000;
    localparam logic [3:0] ALU_SUB = 4'b0001;
    localparam logic [3:0] ALU_AND = 4'b0010;
    localparam logic [3:0] ALU_OR = 4'b0011;
    localparam logic [3:0] ALU_XOR = 4'b0100;
    localparam logic [3:0] ALU_SLL = 4'b0101;
    localparam logic [3:0] ALU_SRL = 4'b0110;
    localparam logic [3:0] ALU_SRA = 4'b0111;
    localparam logic [3:0] ALU_SLT = 4'b1000;
    localparam logic [3:0] ALU_SLTU = 4'b1001;
    localparam logic [3:0] ALU_PASSB = 4'b1010;  // for LUI: ImmExt is already the final value
    localparam logic [3:0] ALU_MUL = 4'b1011;
    localparam logic [3:0] ALU_MULH = 4'b1100;
    localparam logic [3:0] ALU_MULHSU = 4'b1101;
    localparam logic [3:0] ALU_MULHU = 4'b1110;

    logic [4:0] shamnt;  //shift amount 
    assign shamnt = b[4:0];


    // Full 64-bit product for MUL/MULH/MULHSU/MULHU — a single signed
    // multiplier, whose interpretation (signed/unsigned) is then chosen
    // per operation, exactly as the original Logisim component does.
    logic signed [WIDTH-1:0] a_s, b_s;
    logic [WIDTH-1:0] a_u, b_u;
    logic signed [2*WIDTH-1:0] prod_ss; //signed*signed (MULH)
    logic signed [2*WIDTH-1:0] prod_su; //signed*unsigned (MULHSU)
    logic [2*WIDTH-1:0] prod_uu; //unsigned*unsigned (MULHU, MUL)

    assign a_s=a;
    assign b_s=b;
    assign a_u=a;
    assign b_u=b;

    assign prod_ss= a_s*b_s;
    assign prod_su= a_s*$signed({1'b0, b_u});
    assign prod_uu= a_u*b_u;

    //High/low halves extracted once outside the case statement

    logic [WIDTH-1:0] mul_lo, mulh_hi , mulhsu_hi, mulhu_hi;
    assign mul_lo= prod_uu[WIDTH-1:0];
    assign mulh_hi = prod_ss[2*WIDTH-1:WIDTH];
    assign mulhsu_hi= prod_su[2*WIDTH-1:WIDTH];
    assign mulhu_hi= prod_uu[2*WIDTH-1:WIDTH];

    always_comb begin
        unique case (alu_op)
            ALU_ADD: result= a + b;
            ALU_SUB: result = a- b;
            ALU_AND: result = a & b;
            ALU_OR: result = a | b;
            ALU_XOR: result = a ^ b;
            ALU_SLL: result = a << shamnt;
            ALU_SRL: result = a >> shamnt;
            ALU_SRA: result = $unsigned($signed(a) >>> shamnt);
            ALU_SLT: result = {{(WIDTH-1){1'b0}}, ($signed(a) < $signed(b))};
            ALU_SLTU: result = {{(WIDTH-1){1'b0}}, (a < b)};
            ALU_PASSB: result = b;
            ALU_MUL: result = mul_lo;
            ALU_MULH: result = mulh_hi;
            ALU_MULHSU: result = mulhsu_hi;
            ALU_MULHU:  result = mulhu_hi;
            default:    result = '0;
        endcase 
    end

    assign zero = (result =='0);
    
 endmodule