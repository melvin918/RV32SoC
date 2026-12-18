`include "defines.v"

module exe_r_type (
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
    wire[2:0] funct3 = inst_i[14:12];
    wire[6:0] funct7 = inst_i[31:25];
    wire[4:0] shamt  = op2_i[4:0]; 

    wire is_r_type = ((opcode == `INST_R_M_TYPE) && ((funct7 == 7'b0000000) || (funct7 == 7'b0100000)));

    always @(*) begin
        if ((rst_i == 1'b1) || (is_r_type == 1'b0)) begin
            reg_we_o = `WRITE_DISABLE;
            reg_wdata_o = `ZERO;
        end
        else begin
            reg_we_o = `WRITE_EN;
            reg_wdata_o = `ZERO;

                case (funct3)
                    `INST_OR: begin
                        reg_wdata_o = op1_i | op2_i;
                    end
                    `INST_ADD_SUB: begin
                        if (funct7 == `INST_ADD)
                            reg_wdata_o = op1_i + op2_i;
                        else if (funct7 == `INST_SUB)
                            reg_wdata_o = op1_i - op2_i;
                        else 
                            reg_wdata_o = `ZERO;
                    end
                    `INST_AND: begin
                        reg_wdata_o = op1_i & op2_i;
                    end
                    `INST_XOR: begin
                        reg_wdata_o = op1_i ^ op2_i;
                    end
                    `INST_SLL: begin
                        reg_wdata_o = op1_i <<  shamt;
                    end
                    `INST_SLT: begin
                        reg_wdata_o = ($signed(op1_i) < $signed(op2_i)) ? 32'b1 : 32'b0;
                    end
                    `INST_SLTU: begin
                        reg_wdata_o = (op1_i < op2_i) ? 32'b1 : 32'b0;
                    end
                    `INST_SRL_SRA: begin

                        if (funct7 == `INST_SRL)
                            reg_wdata_o = op1_i >> shamt;
                        else if (funct7 == `INST_SRA)
                            reg_wdata_o = $signed(op1_i) >>> shamt;
                        else 
                            reg_wdata_o = `ZERO;
                    end

                    default: begin
                        reg_wdata_o = `ZERO;
                        reg_we_o = `WRITE_DISABLE;
                    end
                endcase
        end
    end

endmodule
