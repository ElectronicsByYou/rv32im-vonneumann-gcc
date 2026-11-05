//Program counter 

module pc #(
    parameter int WIDTH = 32
)(
    input logic clk,
    input logic rst_n,  //active-low asynchronous reset
    input logic pc_write,   //PCWrite enable
    input logic [2:0] pc_sel,   //PCSrc
    input logic [WIDTH-1:0] branch_target,  //PC + Imm (taken brancj or JAL)
    input logic [WIDTH-1:0] jalr_target,    //(rs1+imm) with bit0 forced to 0
    input logic [WIDTH-1:0] mtvec,  //trap vector (interrupt entry)
    input logic [WIDTH-1:0] mepc,   //saved PC (MRET return adress)
    output logic [WIDTH-1:0] pc,    //current PC value (PC_old in logisim)
    output logic [WIDTH-1:0] pc_plus4   //PC+4
);
    
    localparam logic [2:0] PC_NEXT = 3'b000;    //defaul: sequential execution
    localparam logic [2:0] PC_BRANCH =3'b001;    //taken branch or JAL target
    localparam logic [2:0] PC_JALR = 3'b010;    //JALR target
    localparam logic [2:0] PC_TRAP = 3'b011;    //interrupt entry -> mtvec
    localparam logic [2:0]PC_MRET = 3'b100;     //interrupt return -> mepc

    logic [WIDTH-1:0] next_pc;

    assign pc_plus4 = pc + WIDTH'(4);

    always_comb begin : next_pc_logic
        unique case (pc_sel)
            PC_NEXT:    next_pc = pc_plus4;
            PC_BRANCH:  next_pc = branch_target;
            PC_JALR:    next_pc = jalr_target;
            PC_TRAP:    next_pc = mtvec;
            PC_MRET:    next_pc = mepc;
            default:    next_pc = pc_plus4;
        endcase

    end

    always_ff @( posedge clk or negedge rst_n ) begin : pc_reg
        if (!rst_n)begin
            pc <= '0;
        end
        else if (pc_write) begin
            pc <= next_pc;
        end        
    end

endmodule