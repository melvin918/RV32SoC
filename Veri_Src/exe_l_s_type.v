`include "defines.v"

module exe_l_s_type (
    input wire rst_i,

    //from id_exe_reg
    input wire [`DATA_WIDTH-1:0] inst_i,
    input wire [`DATA_WIDTH-1:0] op1_i,  
    input wire [`DATA_WIDTH-1:0] op2_i,  

    //to exe_mem_reg
    //for reg            write or not
    output reg reg_we_o,
    output reg [`RDATA_WIDTH-1:0] reg_wdata_o,

    //for mem            write/read and data size(ex: Byte/Halfword/Word)
    output reg mem_we_o,
    output reg [`ADDR_WIDTH-1:0] mem_addr_o,
    output reg [`DATA_WIDTH-1:0] mem_data_o,
    output reg [3:0] mem_op_o

);

    wire[6:0] opcode = inst_i[6:0];
    wire[2:0] funct3 = inst_i[14:12];
    wire[6:0] funct7 = inst_i[31:25];
    wire[4:0] shamt  = op2_i[4:0]; 

    wire is_l_type = (opcode == `INST_L_TYPE);
    wire is_s_type = (opcode == `INST_S_TYPE);   

    wire[`ADDR_WIDTH-1:0] l_addr_offset;
    wire[`ADDR_WIDTH-1:0] s_addr_offset;
    
    assign l_addr_offset = {{20{inst_i[31]}}, inst_i[31:20]};
    assign s_addr_offset = {{20{inst_i[31]}}, inst_i[31:25], inst_i[11:7]};

    always @(*) begin
        if ((rst_i == 1'b1) || ((is_l_type == 1'b0) && is_s_type == 1'b0)) begin
            reg_we_o = `WRITE_DISABLE;
            reg_wdata_o = `ZERO;

            mem_we_o = `WRITE_DISABLE;
            mem_addr_o = `ZERO;
            mem_data_o = `ZERO;
            mem_op_o = `MEM_NOP;
        end
        else if (is_l_type == 1'b1) begin
            
            reg_we_o = `WRITE_EN;
            reg_wdata_o = `ZERO;

            if ((funct3 == `INST_LB) || (funct3 == `INST_LH) || (funct3 == `INST_LW) || (funct3 == `INST_LBU) || (funct3 == `INST_LHU)) begin
                mem_we_o = `WRITE_DISABLE;
                mem_addr_o = $signed(op1_i) + $signed(l_addr_offset);
                mem_data_o = `ZERO;

                case (funct3)
                    `INST_LB:
                        mem_op_o = `LB;
                    `INST_LH:
                        mem_op_o = `LH;
                    `INST_LW:
                        mem_op_o = `LW;
                    `INST_LBU:
                        mem_op_o = `LBU;
                    `INST_LHU:
                        mem_op_o = `LHU;    
                        
                    default:  mem_op_o = `MEM_NOP;
                endcase
            end                
            else begin
                reg_we_o = `WRITE_DISABLE;
                reg_wdata_o = `ZERO;

                mem_we_o = `WRITE_DISABLE;
                mem_addr_o = `ZERO;
                mem_data_o = `ZERO;
                mem_op_o = `MEM_NOP;
            end 
        end
        else if (is_s_type == 1'b1) begin
            
            reg_we_o = `WRITE_DISABLE;
            reg_wdata_o = `ZERO;

            if ((funct3 == `INST_SB) || (funct3 == `INST_SH) || (funct3 == `INST_SW)) begin
                mem_we_o = `WRITE_EN;
                mem_addr_o = $signed(op1_i)+$signed(s_addr_offset);
                mem_data_o = op2_i;

                case (funct3)
                    `INST_SB:
                        mem_op_o = `SB;
                    `INST_SH:
                        mem_op_o = `SH;
                    `INST_SW:
                        mem_op_o = `SW;
                    default:
                        mem_op_o = `MEM_NOP;
                endcase
            end                
            else begin
                reg_we_o = `WRITE_DISABLE;
                reg_wdata_o = `ZERO;

                mem_we_o = `WRITE_DISABLE;
                mem_addr_o = `ZERO;
                mem_data_o = `ZERO;
                mem_op_o = `MEM_NOP;
            end 
        end
        else begin
            reg_we_o = `WRITE_DISABLE;
            reg_wdata_o = `ZERO;

            mem_we_o = `WRITE_DISABLE;
            mem_addr_o = `ZERO;
            mem_data_o = `ZERO;
            mem_op_o = `MEM_NOP;
        end
    end
endmodule
