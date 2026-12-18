`include "defines.v"

module exe_m_type (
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

    wire is_m_type = ((opcode == `INST_R_M_TYPE) && (funct7 == 7'b0000001));

    wire op1_is_signed = (funct3 == `INST_MULH) || (funct3 == `INST_MULHSU);
    wire op2_is_signed = (funct3 == `INST_MULH);

    wire [`DATA_WIDTH:0] m_a = {op1_i[31] & op1_is_signed, op1_i};  
    wire [`DATA_WIDTH:0] m_b = {op2_i[31] & op2_is_signed, op2_i};
    wire [2*`DATA_WIDTH+1:0] m_data;

    wire d_is_signed = ~funct3[0];               
    wire [`DATA_WIDTH-1:0] d_q;
    wire [`DATA_WIDTH-1:0] d_r;

    mul_b33 u_mul_b33 (
        .a_i(m_a),
        .b_i(m_b),
        .data_o(m_data)
    );

    div_signed32 u_div_signed32 (
        .a_i(op1_i),
        .b_i(op2_i),
        .is_signed_i(d_is_signed),
        .q_o(d_q),
        .r_o(d_r)
    );

    always @(*) begin
        if ((rst_i == 1'b1) || (is_m_type == 1'b0)) begin
            reg_we_o = `WRITE_DISABLE;
            reg_wdata_o = `ZERO;
        end
        else begin
            reg_we_o = `WRITE_EN;
            reg_wdata_o = `ZERO;

            case (funct3)
                `INST_MUL: begin
                    reg_wdata_o = m_data[31:0];
                end
                `INST_MULH, `INST_MULHU, `INST_MULHSU: begin
                    reg_wdata_o = m_data[63:32];
                end
                `INST_DIV, `INST_DIVU: begin
                    reg_wdata_o = d_q;
                end
                `INST_REM, `INST_REMU: begin
                    reg_wdata_o = d_r;
                end

                default: begin
                    reg_wdata_o = `ZERO;
                    reg_we_o = `WRITE_DISABLE;
                end
            endcase
        end 
    end

endmodule
