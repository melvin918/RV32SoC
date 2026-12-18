`include "defines.v"

module id(
    input wire rst_i,

    //from if_id_reg
    input wire [`DATA_WIDTH-1:0] inst_i,
    input wire [`ADDR_WIDTH-1:0] inst_addr_i,
    
    //from regfile
    input wire [`RDATA_WIDTH-1:0] reg1_rdata_i,
    input wire [`RDATA_WIDTH-1:0] reg2_rdata_i,

    //from id_exe
    input wire[`RADDR_WIDTH-1:0] exe_rd_i,
    input wire pre_inst_is_load_i,

    //from exe (forwarding)
    input wire exe_reg_we_i,
    input wire [`RADDR_WIDTH-1:0] exe_reg_waddr_i,
    input wire [`RDATA_WIDTH-1:0] exe_reg_wdata_i,

    //from mem (forwarding)
    input wire mem_reg_we_i,
    input wire [`RADDR_WIDTH-1:0] mem_reg_waddr_i,
    input wire [`RDATA_WIDTH-1:0] mem_reg_wdata_i,

    //to regfile
    output reg reg1_re_o,
    output reg reg2_re_o,
    output reg [`RADDR_WIDTH-1:0] reg1_raddr_o,
    output reg [`RADDR_WIDTH-1:0] reg2_raddr_o,

    //to id_exe_reg
    output reg [`DATA_WIDTH-1:0] inst_o,
    output reg [`ADDR_WIDTH-1:0] inst_addr_o,
    output reg [`DATA_WIDTH-1:0] op1_o,
    output reg [`DATA_WIDTH-1:0] op2_o,
    output reg reg_we_o,
    output reg [`RADDR_WIDTH-1:0] reg_waddr_o,

    output reg csr_we_o,
    output reg [`CSR_ADDR_WIDTH-1:0] csr_addr_o,

    output reg stall_o

);

    reg [`RDATA_WIDTH-1:0] op1_o_final;
    reg [`RDATA_WIDTH-1:0] op2_o_final;

    wire [6:0] opcode = inst_i[6:0];
    wire [2:0] funct3 = inst_i[14:12];
    wire [4:0] rd = inst_i[11:7];
    wire [4:0] rs1 = inst_i[19:15];
    wire [4:0] rs2 = inst_i[24:20];

    //forwarding 
    reg [`RDATA_WIDTH-1:0] reg1_rdata_fwd;
    reg [`RDATA_WIDTH-1:0] reg2_rdata_fwd;

    //to id_i_type
    wire i_reg1_re_o;
    wire i_reg2_re_o;
    wire [`RADDR_WIDTH-1:0] i_reg1_raddr_o;
    wire [`RADDR_WIDTH-1:0] i_reg2_raddr_o;
    wire [`RDATA_WIDTH-1:0] i_op1_o;
    wire [`RDATA_WIDTH-1:0] i_op2_o;
    wire i_reg_we_o;
    wire [`RADDR_WIDTH-1:0] i_reg_waddr_o;

    //to id_r_m_type
    wire r_reg1_re_o;
    wire r_reg2_re_o;
    wire [`RADDR_WIDTH-1:0] r_reg1_raddr_o;
    wire [`RADDR_WIDTH-1:0] r_reg2_raddr_o;
    wire [`RDATA_WIDTH-1:0] r_op1_o;
    wire [`RDATA_WIDTH-1:0] r_op2_o;
    wire r_reg_we_o;
    wire [`RADDR_WIDTH-1:0] r_reg_waddr_o;

    //to id_l_s_type
    wire l_s_reg1_re_o;
    wire l_s_reg2_re_o;
    wire [`RADDR_WIDTH-1:0] l_s_reg1_raddr_o;
    wire [`RADDR_WIDTH-1:0] l_s_reg2_raddr_o;
    wire [`RDATA_WIDTH-1:0] l_s_op1_o;
    wire [`RDATA_WIDTH-1:0] l_s_op2_o;
    wire l_s_reg_we_o;
    wire [`RADDR_WIDTH-1:0] l_s_reg_waddr_o;

    //to id_b_j_type
    wire b_j_reg1_re_o;
    wire b_j_reg2_re_o;
    wire [`RADDR_WIDTH-1:0] b_j_reg1_raddr_o;
    wire [`RADDR_WIDTH-1:0] b_j_reg2_raddr_o;
    wire [`RDATA_WIDTH-1:0] b_j_op1_o;
    wire [`RDATA_WIDTH-1:0] b_j_op2_o;
    wire b_j_reg_we_o;
    wire [`RADDR_WIDTH-1:0] b_j_reg_waddr_o;

    //to id_u_type
    wire u_reg1_re_o;
    wire u_reg2_re_o;
    wire [`RADDR_WIDTH-1:0] u_reg1_raddr_o;
    wire [`RADDR_WIDTH-1:0] u_reg2_raddr_o;
    wire [`RDATA_WIDTH-1:0] u_op1_o;
    wire [`RDATA_WIDTH-1:0] u_op2_o;
    wire u_reg_we_o;
    wire [`RADDR_WIDTH-1:0] u_reg_waddr_o;

    //system type (csr)
    wire is_csrrw = (opcode == `INST_TYPE_SYSTEM) && (funct3 == `INST_CSRRW);
    wire is_csrrs = (opcode == `INST_TYPE_SYSTEM) && (funct3 == `INST_CSRRS);
    wire is_csrrc = (opcode == `INST_TYPE_SYSTEM) && (funct3 == `INST_CSRRC);

    //rs used or not (avoid false stall on imm field)
    wire rs1_used = (opcode == `INST_I_TYPE) || (opcode == `INST_R_M_TYPE) || (opcode == `INST_L_TYPE) || (opcode == `INST_S_TYPE) || (opcode == `INST_B_TYPE) || (opcode == `INST_J_TYPE_JALR) || (is_csrrw == 1'b1) || (is_csrrs == 1'b1) || (is_csrrc == 1'b1);
    wire rs2_used = (opcode == `INST_R_M_TYPE) || (opcode == `INST_S_TYPE) || (opcode == `INST_B_TYPE);

    wire is_load_hazard;
    assign is_load_hazard = (pre_inst_is_load_i == 1'b1) && (exe_rd_i != `ZERO_REG) && (((rs1_used == 1'b1) && (rs1 == exe_rd_i)) || ((rs2_used == 1'b1) && (rs2 == exe_rd_i)));

    always @(*) begin
        if (rs1 == `ZERO_REG)
            reg1_rdata_fwd = `ZERO;
        else if ((exe_reg_we_i == `WRITE_EN) && (exe_reg_waddr_i == rs1))
            reg1_rdata_fwd = exe_reg_wdata_i;
        else if ((mem_reg_we_i == `WRITE_EN) && (mem_reg_waddr_i == rs1))
            reg1_rdata_fwd = mem_reg_wdata_i;
        else
            reg1_rdata_fwd = reg1_rdata_i;
    end

    always @(*) begin
        if (rs2 == `ZERO_REG)
            reg2_rdata_fwd = `ZERO;
        else if ((exe_reg_we_i == `WRITE_EN) && (exe_reg_waddr_i == rs2))
            reg2_rdata_fwd = exe_reg_wdata_i;
        else if ((mem_reg_we_i == `WRITE_EN) && (mem_reg_waddr_i == rs2))
            reg2_rdata_fwd = mem_reg_wdata_i;
        else
            reg2_rdata_fwd = reg2_rdata_i;
    end

    id_i_type id_i_type0(
        .inst_i(inst_i),
        .reg1_rdata_i(reg1_rdata_fwd),
        .reg2_rdata_i(reg2_rdata_fwd),
        .reg1_raddr_o(i_reg1_raddr_o),
        .reg2_raddr_o(i_reg2_raddr_o),
        .reg1_re_o(i_reg1_re_o),
        .reg2_re_o(i_reg2_re_o),
        .op1_o(i_op1_o),
        .op2_o(i_op2_o),
        .reg_we_o(i_reg_we_o),
        .reg_waddr_o(i_reg_waddr_o)
    );

    id_r_m_type id_r_m_type0(
        .inst_i(inst_i),
        .reg1_rdata_i(reg1_rdata_fwd),
        .reg2_rdata_i(reg2_rdata_fwd),
        .reg1_raddr_o(r_reg1_raddr_o),
        .reg2_raddr_o(r_reg2_raddr_o),
        .reg1_re_o(r_reg1_re_o),
        .reg2_re_o(r_reg2_re_o),
        .op1_o(r_op1_o),
        .op2_o(r_op2_o),
        .reg_we_o(r_reg_we_o),
        .reg_waddr_o(r_reg_waddr_o)
     );

    id_l_s_type id_l_s_type0(
        .inst_i(inst_i),
        .rst_i(rst_i),
        .reg1_rdata_i(reg1_rdata_fwd),
        .reg2_rdata_i(reg2_rdata_fwd),
        .reg1_raddr_o(l_s_reg1_raddr_o),
        .reg2_raddr_o(l_s_reg2_raddr_o),
        .reg1_re_o(l_s_reg1_re_o),
        .reg2_re_o(l_s_reg2_re_o),
        .op1_o(l_s_op1_o),
        .op2_o(l_s_op2_o),
        .reg_we_o(l_s_reg_we_o),
        .reg_waddr_o(l_s_reg_waddr_o)
    );

    id_b_j_type id_b_j_type0(
        .inst_i(inst_i),
        .rst_i(rst_i),
        .reg1_rdata_i(reg1_rdata_fwd),
        .reg2_rdata_i(reg2_rdata_fwd),
        .reg1_raddr_o(b_j_reg1_raddr_o),
        .reg2_raddr_o(b_j_reg2_raddr_o),
        .reg1_re_o(b_j_reg1_re_o),
        .reg2_re_o(b_j_reg2_re_o),
        .op1_o(b_j_op1_o),
        .op2_o(b_j_op2_o),
        .reg_we_o(b_j_reg_we_o),
        .reg_waddr_o(b_j_reg_waddr_o)
    );

    id_u_type id_u_type0(
        .inst_i(inst_i),
        .inst_addr_i(inst_addr_i),
        .rst_i(rst_i),
        .reg1_rdata_i(reg1_rdata_fwd),
        .reg2_rdata_i(reg2_rdata_fwd),
        .reg1_raddr_o(u_reg1_raddr_o),
        .reg2_raddr_o(u_reg2_raddr_o),
        .reg1_re_o(u_reg1_re_o),
        .reg2_re_o(u_reg2_re_o),
        .op1_o(u_op1_o),
        .op2_o(u_op2_o),
        .reg_we_o(u_reg_we_o),
        .reg_waddr_o(u_reg_waddr_o)
    );

    always @(*) begin
        if(rst_i == 1'b1) begin
            inst_o = `NOP;
            inst_addr_o = `ZERO;
            reg1_raddr_o = `ZERO_REG;
            reg2_raddr_o = `ZERO_REG;
            reg1_re_o = `READ_DISABLE;
            reg2_re_o = `READ_DISABLE;
            reg_we_o = `WRITE_DISABLE;
            reg_waddr_o = `ZERO_REG;
            op1_o_final = `ZERO;
            op2_o_final = `ZERO;            
            csr_we_o = `WRITE_DISABLE; 
            csr_addr_o = {`CSR_ADDR_WIDTH{1'b0}};
        end
        else begin
            inst_o = `NOP;
            inst_addr_o = `ZERO;
            reg1_raddr_o = `ZERO_REG;
            reg2_raddr_o = `ZERO_REG;
            reg1_re_o = `READ_DISABLE;
            reg2_re_o = `READ_DISABLE;
            reg_we_o = `WRITE_DISABLE;
            reg_waddr_o = `ZERO_REG;
            op1_o_final = `ZERO;
            op2_o_final = `ZERO;       
            csr_we_o = `WRITE_DISABLE;
            csr_addr_o = {`CSR_ADDR_WIDTH{1'b0}};

            case(opcode)
                `INST_I_TYPE: begin
                    inst_o = inst_i;
                    inst_addr_o = inst_addr_i;
                    op1_o_final = i_op1_o;
                    op2_o_final = i_op2_o;     
                    reg1_raddr_o = i_reg1_raddr_o;
                    reg2_raddr_o = i_reg2_raddr_o;
                    reg1_re_o = i_reg1_re_o;
                    reg2_re_o = i_reg2_re_o;
                    reg_we_o = i_reg_we_o;
                    reg_waddr_o = i_reg_waddr_o;
                end

                `INST_R_M_TYPE: begin 
                    inst_o = inst_i;
                    inst_addr_o = inst_addr_i;
                    reg1_raddr_o = r_reg1_raddr_o;
                    reg2_raddr_o = r_reg2_raddr_o;
                    reg1_re_o = r_reg1_re_o;
                    reg2_re_o = r_reg2_re_o;
                    op1_o_final = r_op1_o;
                    op2_o_final = r_op2_o;
                    reg_we_o = r_reg_we_o;
                    reg_waddr_o = r_reg_waddr_o;
                end

                `INST_L_TYPE, `INST_S_TYPE: begin
                    inst_o = inst_i;
                    inst_addr_o = inst_addr_i;
                    op1_o_final = l_s_op1_o;
                    op2_o_final = l_s_op2_o;     
                    reg1_raddr_o = l_s_reg1_raddr_o;
                    reg2_raddr_o = l_s_reg2_raddr_o;
                    reg1_re_o = l_s_reg1_re_o;
                    reg2_re_o = l_s_reg2_re_o;
                    reg_we_o = l_s_reg_we_o;
                    reg_waddr_o = l_s_reg_waddr_o;
                end

                `INST_B_TYPE, `INST_J_TYPE_JAL, `INST_J_TYPE_JALR: begin
                    inst_o = inst_i;
                    inst_addr_o = inst_addr_i;
                    op1_o_final = b_j_op1_o;
                    op2_o_final = b_j_op2_o;
                    reg1_raddr_o = b_j_reg1_raddr_o;
                    reg2_raddr_o = b_j_reg2_raddr_o;
                    reg1_re_o = b_j_reg1_re_o;
                    reg2_re_o = b_j_reg2_re_o;
                    reg_we_o = b_j_reg_we_o;
                    reg_waddr_o = b_j_reg_waddr_o;
                end

                `INST_U_TYPE_LUI, `INST_U_TYPE_AUIPC: begin
                    inst_o = inst_i;
                    inst_addr_o = inst_addr_i;
                    op1_o_final = u_op1_o;
                    op2_o_final = u_op2_o;
                    reg1_raddr_o = u_reg1_raddr_o;
                    reg2_raddr_o = u_reg2_raddr_o;
                    reg1_re_o = u_reg1_re_o;
                    reg2_re_o = u_reg2_re_o;
                    reg_we_o = u_reg_we_o;
                    reg_waddr_o = u_reg_waddr_o;
                end

                `INST_TYPE_SYSTEM: begin
                    case(funct3)
                        `INST_CSRRW, `INST_CSRRS, `INST_CSRRC: begin
                            inst_o = inst_i;
                            inst_addr_o = inst_addr_i;
                            op1_o_final = reg1_rdata_fwd;
                            op2_o_final = `ZERO;
                            reg1_raddr_o = rs1;
                            reg2_raddr_o = `ZERO_REG;
                            reg1_re_o = `READ_EN;
                            reg2_re_o = `READ_DISABLE;
                            reg_we_o = `WRITE_EN;
                            reg_waddr_o = rd;
                            csr_we_o = `WRITE_EN;
                            csr_addr_o = inst_i[31:20];
                        end

                        `INST_CSRRWI, `INST_CSRRSI, `INST_CSRRCI: begin
                            inst_o = inst_i;
                            inst_addr_o = inst_addr_i;
                            op1_o_final = `ZERO;
                            op2_o_final = `ZERO;
                            reg1_raddr_o = `ZERO_REG;
                            reg2_raddr_o = `ZERO_REG;
                            reg1_re_o = `READ_DISABLE;
                            reg2_re_o = `READ_DISABLE;
                            reg_we_o = `WRITE_EN;
                            reg_waddr_o = rd;
                            csr_we_o = `WRITE_EN;
                            csr_addr_o = inst_i[31:20];
                        end

                        default: begin
                        end
                    endcase
                end

                default: begin
                end
            endcase
        end
    end

    always @(*) begin
        if (rst_i == 1'b1)
            op1_o = `ZERO;
        else
            op1_o = op1_o_final;
    end

    always @(*) begin
        if (rst_i == 1'b1)
            op2_o = `ZERO;
        else
            op2_o = op2_o_final;
    end

    always @(*) begin
        if (rst_i == 1'b1)
            stall_o = `NOSTOP;
        else if (is_load_hazard)
            stall_o = `STOP;
        else
            stall_o = `NOSTOP;
    end

           
endmodule
