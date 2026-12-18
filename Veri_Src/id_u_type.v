`include "defines.v"

module id_u_type(
    input wire rst_i,
    input wire [`DATA_WIDTH-1:0] inst_i,
    input wire [`ADDR_WIDTH-1:0] inst_addr_i,
    input wire [`DATA_WIDTH-1:0] reg1_rdata_i,
    input wire [`DATA_WIDTH-1:0] reg2_rdata_i,

    output reg [`RADDR_WIDTH-1:0] reg1_raddr_o,  //rs1
    output reg [`RDATA_WIDTH-1:0] op1_o,         //Operand1（運算元）
    output reg reg1_re_o,

    output reg [`RADDR_WIDTH-1:0] reg2_raddr_o,  //rs2
    output reg [`RDATA_WIDTH-1:0] op2_o,         //Operand2（運算元)
    output reg reg2_re_o,

    output reg reg_we_o,
    output reg [`RADDR_WIDTH-1:0] reg_waddr_o    //rd
);

    wire[6:0] opcode = inst_i[6:0];
    wire[4:0] rd = inst_i[11:7];

    wire is_lui = (opcode == `INST_U_TYPE_LUI);
    wire is_auipc = (opcode == `INST_U_TYPE_AUIPC);

    always @(*) begin 
        if (rst_i == 1'b1) begin
            reg1_raddr_o = `ZERO_REG;
            reg2_raddr_o = `ZERO_REG;
            reg1_re_o = `READ_DISABLE;
            reg2_re_o = `READ_DISABLE;
            op1_o = `ZERO;
            op2_o = `ZERO;
            reg_we_o = `WRITE_DISABLE;
            reg_waddr_o = `ZERO_REG;
        end
        else if (is_lui == 1'b1) begin
            reg1_raddr_o = `ZERO_REG;
            reg2_raddr_o = `ZERO_REG;
            reg1_re_o = `READ_DISABLE;
            reg2_re_o = `READ_DISABLE;
            op1_o = `ZERO;
            op2_o = {inst_i[31:12], 12'b0};
            reg_we_o = `WRITE_EN;
            reg_waddr_o = rd;
        end
        else if (is_auipc == 1'b1) begin
            reg1_raddr_o = `ZERO_REG;
            reg2_raddr_o = `ZERO_REG;
            reg1_re_o = `READ_DISABLE;
            reg2_re_o = `READ_DISABLE;
            op1_o = inst_addr_i;
            op2_o = {inst_i[31:12], 12'b0};
            reg_we_o = `WRITE_EN;
            reg_waddr_o = rd;
        end
        else begin
            reg1_raddr_o = `ZERO_REG;
            reg2_raddr_o = `ZERO_REG;
            reg1_re_o = `READ_DISABLE;
            reg2_re_o = `READ_DISABLE;
            op1_o = `ZERO;
            op2_o = `ZERO;
            reg_we_o = `WRITE_DISABLE;
            reg_waddr_o = `ZERO_REG;
        end
    end
endmodule
