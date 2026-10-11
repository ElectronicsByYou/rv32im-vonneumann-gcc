// Envoie "Hello\r\n" une fois par seconde sur l'UART du Basys 3
module top (
    input  logic clk,     // 100 MHz
    input  logic btnC,    // reset (bouton central)
    output logic RsTx     // FPGA -> PC
);
    localparam int CLK_FREQ = 100_000_000;
    localparam int N        = 7;
    localparam logic [7:0] MSG [N] = '{"H", "e", "l", "l", "o", 8'h0D, 8'h0A};

    logic [7:0]                  data;
    logic                        valid, ready;
    logic [$clog2(N+1)-1:0]      idx;
    logic [$clog2(CLK_FREQ)-1:0] timer;

    assign valid = (idx < N);
    assign data  = valid ? MSG[idx] : 8'h00;

    always_ff @(posedge clk) begin
        if (btnC) begin
            idx   <= '0;
            timer <= '0;
        end else if (valid) begin
            if (ready) idx <= idx + 1'b1;          // octet accepte, on passe au suivant
        end else if (timer == CLK_FREQ - 1) begin  // pause d'une seconde, puis on recommence
            timer <= '0;
            idx   <= '0;
        end else begin
            timer <= timer + 1'b1;
        end
    end

    uart_tx #(.CLK_FREQ(CLK_FREQ), .BAUD(115_200)) u_tx (
        .clk  (clk),
        .rst  (btnC),
        .data (data),
        .valid(valid),
        .ready(ready),
        .tx   (RsTx)
    );
endmodule