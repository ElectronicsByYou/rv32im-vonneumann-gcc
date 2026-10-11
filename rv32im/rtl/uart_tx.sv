// Emetteur UART 8N1 (8 bits de donnees, pas de parite, 1 bit de stop)
// Interface valid/ready : l'octet est pris au cycle ou valid && ready.
module uart_tx #(
    parameter int CLK_FREQ = 100_000_000,
    parameter int BAUD     = 115_200
)(
    input  logic       clk,
    input  logic       rst,
    input  logic [7:0] data,
    input  logic       valid,
    output logic       ready,
    output logic       tx
);
    localparam int DIV = CLK_FREQ / BAUD;   // 868 cycles par bit a 100 MHz

    logic [$clog2(DIV)-1:0] baud_cnt;
    logic [3:0]             bit_cnt;
    logic [9:0]             shreg;          // {stop, data[7:0], start}
    logic                   busy;

    assign ready = !busy;
    assign tx    = shreg[0];                // ligne au repos = 1

    always_ff @(posedge clk) begin
        if (rst) begin
            busy     <= 1'b0;
            shreg    <= '1;
            baud_cnt <= '0;
            bit_cnt  <= '0;
        end else if (!busy) begin
            if (valid) begin
                shreg    <= {1'b1, data, 1'b0};   // LSB envoye en premier
                baud_cnt <= '0;
                bit_cnt  <= '0;
                busy     <= 1'b1;
            end
        end else if (baud_cnt == DIV - 1) begin
            baud_cnt <= '0;
            shreg    <= {1'b1, shreg[9:1]};
            if (bit_cnt == 4'd9) busy <= 1'b0;    // start + 8 data + stop envoyes
            else                 bit_cnt <= bit_cnt + 4'd1;
        end else begin
            baud_cnt <= baud_cnt + 1'b1;
        end
    end
endmodule