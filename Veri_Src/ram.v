`include "defines.v"

module ram (

    input wire rst_i,
    input wire clk_i,

    input wire we_i,
    input wire [`ADDR_WIDTH-1:0] addr_i,
    input wire [`DATA_WIDTH-1:0] data_i,

    output reg [`DATA_WIDTH-1:0] data_o
);

    reg[`DATA_WIDTH-1:0] mem[]

    always @(*) begin
        if (rst_i == 1'b1) 
            data_o = `ZERO;
        else 
            data_o = mem[addr_i[`RAM_ADDR_WIDTH-1:0]];
    end
    
    always @(posedge clk_i) begin
        if ((we_i == `WRITE_EN) & (rst_i == 1'b0))
            mem[addr_i[`RAM_ADDR_WIDTH-1:0]] <= data_i;
    end
endmodule
