`include "defines.v"

module id_b_j_type(
    input wire rst_i,
    input wire [`DATA_WIDTH-1:0] inst_i,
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
    wire[4:0] rs1 = inst_i[19:15];
    wire[4:0] rs2 = inst_i[24:20];

    wire is_b_type = (opcode == `INST_B_TYPE);
    wire is_jal    = (opcode == `INST_J_TYPE_JAL);
    wire is_jalr   = (opcode == `INST_J_TYPE_JALR);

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
        else if (is_b_type == 1'b1) begin
            reg1_raddr_o = rs1;
            reg2_raddr_o = rs2;
            reg1_re_o = `READ_EN;
            reg2_re_o = `READ_EN;
            op1_o = reg1_rdata_i;
            op2_o = reg2_rdata_i;
            reg_we_o = `WRITE_DISABLE;
            reg_waddr_o = `ZERO_REG;
        end
        else if (is_jal == 1'b1) begin
            reg1_raddr_o = `ZERO_REG;
            reg2_raddr_o = `ZERO_REG;
            reg1_re_o = `READ_DISABLE;
            reg2_re_o = `READ_DISABLE;
            op1_o = `ZERO;
            op2_o = `ZERO;
            reg_we_o = `WRITE_EN;
            reg_waddr_o = rd;
        end
        else if (is_jalr == 1'b1) begin
            reg1_raddr_o = rs1;
            reg2_raddr_o = `ZERO_REG;
            reg1_re_o = `READ_EN;
            reg2_re_o = `READ_DISABLE;
            op1_o = reg1_rdata_i;
            op2_o = `ZERO;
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
