`include "defines.v"

module exe_b_j_type (
    input wire rst_i,

    //from id_exe_reg
    input wire [`DATA_WIDTH-1:0] inst_i,
    input wire [`ADDR_WIDTH-1:0] inst_addr_i,

    input wire [`DATA_WIDTH-1:0] op1_i,  
    input wire [`DATA_WIDTH-1:0] op2_i,  

    output reg reg_we_o,
    output reg [`RDATA_WIDTH-1:0] reg_wdata_o,
    output reg jump_en_o,
    output reg [`ADDR_WIDTH-1:0] jump_addr_o

);

    wire[6:0] opcode = inst_i[6:0];
    wire[2:0] funct3 = inst_i[14:12];

    wire [`ADDR_WIDTH-1:0] pc;
    assign pc = inst_addr_i;

    always @(*) begin
        if (rst_i == 1'b1) begin
            jump_addr_o = `ZERO;
            jump_en_o = 1'b0;
            reg_we_o = `WRITE_DISABLE;
            reg_wdata_o = `ZERO;
        end
        else begin

            jump_addr_o = `ZERO;
            jump_en_o = 1'b0;
            reg_we_o = `WRITE_DISABLE;
            reg_wdata_o = `ZERO;

            case(opcode)
                `INST_B_TYPE:begin
                    jump_addr_o = pc + {{20{inst_i[31]}}, inst_i[7], inst_i[30:25], inst_i[11:8], 1'b0};

                    case(funct3)
                        `INST_BEQ:begin
                            jump_en_o = (op1_i == op2_i);
                        end
                        `INST_BNE:begin
                            jump_en_o = ~(op1_i == op2_i);
                        end
                        `INST_BLT:begin
                            jump_en_o = ($signed(op1_i) < $signed(op2_i));
                        end
                        `INST_BGE:begin
                            jump_en_o = ($signed(op1_i) >= $signed(op2_i));
                        end
                        `INST_BLTU:begin
                            jump_en_o = (op1_i < op2_i);
                        end
                        `INST_BGEU:begin
                            jump_en_o = (op1_i >=op2_i);
                        end
                        
                        default:begin
                            jump_addr_o = `ZERO;
                            jump_en_o = 1'b0;
                        end
                    endcase
                end
                `INST_J_TYPE_JAL: begin
                    jump_addr_o = pc + {{12{inst_i[31]}}, inst_i[19:12], inst_i[20], inst_i[30:21], 1'b0};
                    jump_en_o = 1'b1;
                    reg_we_o = `WRITE_EN;
                    reg_wdata_o = pc + 4;

                end
                `INST_J_TYPE_JALR: begin
                    jump_addr_o = (op1_i + {{20{inst_i[31]}}, inst_i[31:20]}) & {{31{1'b1}}, 1'b0};
                    jump_en_o = 1'b1;
                    reg_we_o = `WRITE_EN;
                    reg_wdata_o = pc + 4;
                end 

                default:begin
                    jump_addr_o = `ZERO;
                    jump_en_o = 1'b0;
                    reg_we_o = `WRITE_DISABLE;
                    reg_wdata_o = `ZERO;
                end
            endcase
        end
    end
endmodule
