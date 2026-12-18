`include "defines.v"

module exe_u_type (
    input wire rst_i,

    //from id_exe_reg
    input wire [`DATA_WIDTH-1:0] inst_i,
    input wire [`RDATA_WIDTH-1:0] op1_i,  
    input wire [`RDATA_WIDTH-1:0] op2_i,  

    //to exe_mem_reg
    output reg reg_we_o,
    output reg [`RDATA_WIDTH-1:0] reg_wdata_o
);

    wire[6:0] opcode = inst_i[6:0];


    wire is_lui = (opcode == `INST_U_TYPE_LUI);
    wire is_auipc = (opcode == `INST_U_TYPE_AUIPC);

    always @(*) begin
        if ((rst_i == 1'b1) || ((is_lui == 1'b0) && (is_auipc == 1'b0))) begin
            reg_we_o = `WRITE_DISABLE;
            reg_wdata_o = `ZERO;
        end
        else if ((is_lui == 1'b1) || (is_auipc == 1'b1)) begin
            reg_we_o = `WRITE_EN;
            reg_wdata_o = op1_i + op2_i;
        end
        else begin
                reg_we_o = `WRITE_DISABLE;
                reg_wdata_o = `ZERO;
        end
    end
endmodule
