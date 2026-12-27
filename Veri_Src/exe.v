`include "defines.v"

module exe (
    input wire rst_i,

    //from id_exe_reg
    input wire [`DATA_WIDTH-1:0] inst_i,
    input wire [`ADDR_WIDTH-1:0] inst_addr_i,
    input wire [`RDATA_WIDTH-1:0] op1_i,  
    input wire [`RDATA_WIDTH-1:0] op2_i,  
    input wire reg_we_i,
    input wire [`RADDR_WIDTH-1:0] reg_waddr_i,
    input wire csr_we_i,
    input wire [`CSR_ADDR_WIDTH-1:0] csr_addr_i,
    input wire [`DATA_WIDTH-1:0] csr_rdata_i,
    input wire [`DATA_WIDTH-1:0] exception_i,
    input wire [`DATA_WIDTH-1:0] exception_val_i,
    input wire pred_taken_i,
    input wire [`ADDR_WIDTH-1:0] pred_target_i,

    //to exe_mem_reg
    output reg reg_we_o,
    output reg [`RADDR_WIDTH-1:0] reg_waddr_o,
    output reg [`RDATA_WIDTH-1:0] reg_wdata_o,

    output reg mem_we_o,
    output reg [`ADDR_WIDTH-1:0] mem_addr_o,
    output reg [`DATA_WIDTH-1:0] mem_data_o,
    output reg [3:0] mem_op_o,
    output reg [`CSR_ADDR_WIDTH-1:0] csr_raddr_o,
    output reg csr_we_o,
    output reg [`CSR_ADDR_WIDTH-1:0] csr_waddr_o,
    output reg [`DATA_WIDTH-1:0] csr_wdata_o,

    //to exe_mem_reg (trap info)
    output wire [`ADDR_WIDTH-1:0] inst_addr_o,
    output reg [`DATA_WIDTH-1:0] exception_o,
    output reg [`DATA_WIDTH-1:0] exception_val_o,

    //to pipe_ctrl
    output reg [`ADDR_WIDTH-1:0] jump_addr_o,
    output reg jump_en_o,
    output wire redirect_en_o,                        // prediction was wrong
    output wire [`ADDR_WIDTH-1:0] redirect_addr_o,

    //to branch_predict
    output wire bp_upd_en_o,
    output reg stall_o
    
);

    wire[6:0] opcode = inst_i[6:0];
    wire[6:0] funct7 = inst_i[31:25];

    //trap info: handled in MEM
    assign inst_addr_o = inst_addr_i;

    //taken jump to a target that is not 4-byte aligned
    always @(*) begin
        exception_o = exception_i;
        exception_val_o = exception_val_i;
        if ((exception_i == `ZERO) && (jump_en_o == 1'b1) && (jump_addr_o[1:0] != 2'b00)) begin
            exception_o[`EXC_INST_MISALIGN] = 1'b1;
            exception_val_o = jump_addr_o;
        end
    end

    //check the prediction: direction or target differs from the real result
    //(a bubble has pred_taken = 0 and jump_en = 0, never redirects)
    wire [`ADDR_WIDTH-1:0] pc_plus4 = inst_addr_i + 4;
    assign redirect_en_o = (pred_taken_i != jump_en_o) || ((jump_en_o == 1'b1) && (pred_target_i != jump_addr_o));
    assign redirect_addr_o = (jump_en_o == 1'b1) ? jump_addr_o : pc_plus4;

    //train on every branch / jump, and on any other inst that was predicted taken (old code changed).
    //never learn a jump to pc + 4: fence.i runs as one and must always flush IF / ID
    wire is_b_j = (opcode == `INST_B_TYPE) || (opcode == `INST_J_TYPE_JAL) || (opcode == `INST_J_TYPE_JALR);
    wire bad_target = (jump_en_o == 1'b1) && ((jump_addr_o == pc_plus4) || (jump_addr_o[1:0] != 2'b00));
    assign bp_upd_en_o = ((is_b_j == 1'b1) || (pred_taken_i == 1'b1)) && (bad_target == 1'b0);

    // to exe_i_type
    wire [`RDATA_WIDTH-1:0] i_reg_wdata;
    wire i_reg_we;
    
    // to exe_r_type
    wire [`RDATA_WIDTH-1:0] r_reg_wdata;
    wire r_reg_we;

    // to exe_m_type
    wire [`RDATA_WIDTH-1:0] m_reg_wdata;
    wire m_reg_we;

    wire l_s_reg_we;
    wire [`RDATA_WIDTH-1:0] l_s_reg_wdata;
    wire l_s_mem_we;
    wire [`ADDR_WIDTH-1:0] l_s_mem_addr;
    wire [`DATA_WIDTH-1:0] l_s_mem_data;
    wire [3:0] l_s_mem_op;

    // to exe_b_j_type
    wire [`ADDR_WIDTH-1:0] b_j_jump_addr;
    wire b_j_jump_en;
    wire [`RDATA_WIDTH-1:0] b_j_reg_wdata;
    wire b_j_reg_we;

    // to exe_u_type
    wire [`RDATA_WIDTH-1:0] u_reg_wdata;
    wire u_reg_we;

    // to exe_system_type
    wire sys_reg_we;
    wire [`RDATA_WIDTH-1:0] sys_reg_wdata;
    wire sys_csr_we;
    wire [`DATA_WIDTH-1:0] sys_csr_wdata;

    exe_i_type u_exe_i_type (
        .rst_i(rst_i),
        .inst_i(inst_i),
        .op1_i(op1_i),
        .op2_i(op2_i),
        .reg_we_o(i_reg_we),
        .reg_wdata_o(i_reg_wdata)
    );

    exe_r_type u_exe_r_type (
        .rst_i(rst_i),
        .inst_i(inst_i),
        .op1_i(op1_i),
        .op2_i(op2_i),
        .reg_we_o(r_reg_we),
        .reg_wdata_o(r_reg_wdata)
    );

    exe_m_type u_exe_m_type (
        .rst_i(rst_i),
        .inst_i(inst_i),
        .op1_i(op1_i),
        .op2_i(op2_i),
        .reg_we_o(m_reg_we),
        .reg_wdata_o(m_reg_wdata)
    );

    exe_l_s_type u_exe_l_s_type (
        .rst_i(rst_i),
        .inst_i(inst_i),
        .op1_i(op1_i),
        .op2_i(op2_i),
        .reg_we_o(l_s_reg_we),
        .reg_wdata_o(l_s_reg_wdata),
        .mem_we_o(l_s_mem_we),
        .mem_addr_o(l_s_mem_addr),
        .mem_data_o(l_s_mem_data),
        .mem_op_o(l_s_mem_op)
    );
    
    exe_b_j_type u_exe_b_j_type (
        .rst_i(rst_i),
        .inst_i(inst_i),
        .inst_addr_i(inst_addr_i),
        .op1_i(op1_i),
        .op2_i(op2_i),
        .reg_we_o(b_j_reg_we),
        .reg_wdata_o(b_j_reg_wdata),
        .jump_addr_o(b_j_jump_addr),
        .jump_en_o(b_j_jump_en)
    );

    exe_u_type u_exe_u_type (
        .rst_i(rst_i),
        .inst_i(inst_i),
        .op1_i(op1_i),
        .op2_i(op2_i),
        .reg_we_o(u_reg_we),
        .reg_wdata_o(u_reg_wdata)
    );

    exe_system_type u_exe_system_type (
        .rst_i(rst_i),
        .inst_i(inst_i),
        .op1_i(op1_i),
        .csr_rdata_i(csr_rdata_i),
        .reg_we_o(sys_reg_we),
        .reg_wdata_o(sys_reg_wdata),
        .csr_we_o(sys_csr_we),
        .csr_wdata_o(sys_csr_wdata)
    );

    always @(*) begin
         if (rst_i == 1'b1) begin
            reg_we_o = `WRITE_DISABLE;
            reg_waddr_o = `ZERO_REG;
            reg_wdata_o = `ZERO;
            jump_addr_o = `ZERO;
            jump_en_o = 1'b0;
            stall_o = `NOSTOP;
            mem_we_o = `WRITE_DISABLE;
            mem_addr_o = `ZERO;
            mem_data_o = `ZERO;
            mem_op_o = `MEM_NOP;
            csr_raddr_o = {`CSR_ADDR_WIDTH{1'b0}};
            csr_we_o = `WRITE_DISABLE;
            csr_waddr_o = {`CSR_ADDR_WIDTH{1'b0}};
            csr_wdata_o = `ZERO;
        end
        else begin
            reg_waddr_o = reg_waddr_i;
            reg_wdata_o = `ZERO;
            reg_we_o = `WRITE_DISABLE;
            jump_addr_o = `ZERO;
            jump_en_o = 1'b0;
            stall_o = `NOSTOP;
            mem_we_o = `WRITE_DISABLE;
            mem_addr_o = `ZERO;
            mem_data_o = `ZERO;
            mem_op_o = `MEM_NOP;
            csr_raddr_o = csr_addr_i;
            csr_we_o = csr_we_i;
            csr_waddr_o = csr_addr_i;
            csr_wdata_o = `ZERO;

            case (opcode)
                `INST_I_TYPE: begin
                    reg_wdata_o = i_reg_wdata;
                    reg_we_o = i_reg_we;
                end
                `INST_R_M_TYPE: begin
                    if (funct7 == 7'b0000001) begin
                        reg_wdata_o = m_reg_wdata;
                        reg_we_o = m_reg_we;
                    end
                    else begin 
                        reg_wdata_o = r_reg_wdata;
                        reg_we_o = r_reg_we;
                    end
                end
                `INST_L_TYPE, `INST_S_TYPE: begin
                    reg_we_o = l_s_reg_we;
                    reg_wdata_o = l_s_reg_wdata;
                    mem_we_o = l_s_mem_we;
                    mem_addr_o = l_s_mem_addr;
                    mem_data_o = l_s_mem_data;
                    mem_op_o = l_s_mem_op;
                end
                `INST_B_TYPE: begin
                    jump_addr_o = b_j_jump_addr;
                    jump_en_o = b_j_jump_en;
                end
                `INST_J_TYPE_JAL, `INST_J_TYPE_JALR: begin
                    reg_we_o = b_j_reg_we;       
                    reg_wdata_o = b_j_reg_wdata;
                    jump_addr_o = b_j_jump_addr;
                    jump_en_o = b_j_jump_en;
                end
                `INST_U_TYPE_LUI, `INST_U_TYPE_AUIPC: begin
                    reg_we_o = u_reg_we;       
                    reg_wdata_o = u_reg_wdata;
                end
                `INST_TYPE_SYSTEM: begin
                    reg_we_o = sys_reg_we;
                    reg_wdata_o = sys_reg_wdata;
                    csr_we_o = sys_csr_we;
                    csr_wdata_o = sys_csr_wdata;
                end
                default: begin
                    reg_waddr_o = reg_waddr_i;
                    reg_wdata_o = `ZERO;
                    reg_we_o = `WRITE_DISABLE;
                    jump_addr_o = `ZERO;
                    jump_en_o = 1'b0;
                    stall_o = `NOSTOP;
                    mem_we_o = `WRITE_DISABLE;
                    mem_addr_o = `ZERO;
                    mem_data_o = `ZERO;
                    mem_op_o = `MEM_NOP;
                    csr_raddr_o = {`CSR_ADDR_WIDTH{1'b0}};
                    csr_we_o = `WRITE_DISABLE;
                    csr_waddr_o = {`CSR_ADDR_WIDTH{1'b0}};
                    csr_wdata_o = `ZERO;
                end
            endcase
        end
    end

endmodule
