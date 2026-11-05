//register file: 32 registers from x0 to x31, each being 32 bits wide : WIDTH=32
//x0 hardwired to 0 (can't modify x0 value, always set to WIDTH'b0)

module regfile #(
    parameter int WIDTH = 32
) (
    input logic [WIDTH-1:0] DataIn,  //Data to write in a register
    input logic [4:0] rs1, rs2,  //read adresses, rs1=i for register xi
    input logic [4:0] rd,   //write adress
    input logic RegWrite,   //enable signal to write in a register
    input logic clk,
    output logic [WIDTH-1:0] Sa, Sb   //asynchronus reading outputs  Sa[rs1] and Sb[rs2]
);
     
     logic [WIDTH-1:0] regs [1:31];

     //Synchronous writing on clk rising edge
     always_ff @( posedge clk ) begin
        if (RegWrite && rd != 5'd0) begin
            regs[rd] <= DataIn;
        end
        
     end

     //Asynchronous reading (x0 always 0)
     assign Sa = (rs1 == 5'd0)? '0 : regs[rs1];
     assign Sb = (rs2 == 5'd0) ? '0 : regs[rs2];
endmodule