`include "defines.v"

module exe_i_type (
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

    wire is_i_type = (opcode == `INST_I_TYPE);

    always @(*) begin
        if ((rst_i == 1'b1) || (is_i_type == 1'b0)) begin
            reg_we_o = `WRITE_DISABLE;
            reg_wdata_o = `ZERO;
        end
        else begin
            reg_we_o = `WRITE_EN;
            reg_wdata_o = `ZERO;

                case (funct3)
                    `INST_ORI: begin
                        reg_wdata_o = op1_i | op2_i;
                    end
                    `INST_ADDI: begin
                        reg_wdata_o = op1_i + op2_i;
                    end
                    `INST_ANDI: begin
                        reg_wdata_o = op1_i & op2_i;
                    end
                    `INST_XORI: begin
                        reg_wdata_o = op1_i ^ op2_i;
                    end
                    `INST_SLLI: begin
                        reg_wdata_o = op1_i <<  shamt;
                    end
                    `INST_SLTI: begin
                        reg_wdata_o = ($signed(op1_i) < $signed(op2_i)) ? 32'b1 : 32'b0;
                    end
                    `INST_SLTIU: begin
                        reg_wdata_o = (op1_i < op2_i) ? 32'b1 : 32'b0;
                    end
                    `INST_SRLI_SRAI: begin
                        if (funct7 == `INST_SRLI)
                            reg_wdata_o = op1_i >> shamt;
                        else if (funct7 == `INST_SRAI)
                            reg_wdata_o = $signed(op1_i) >>> shamt;
                        else 
                            reg_wdata_o = `ZERO;
                    end

                    default: begin
                        reg_we_o = `WRITE_DISABLE;
                        reg_wdata_o = `ZERO;
                    end
                endcase
            end
    end
endmodule
