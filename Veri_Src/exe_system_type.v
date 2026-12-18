`include "defines.v"

module exe_system_type (
    input wire rst_i,

    // from id_exe_reg
    input wire [`DATA_WIDTH-1:0] inst_i,
    input wire [`RDATA_WIDTH-1:0] op1_i,  

    //from csr (after MEM->EXE forwarding)
    input wire [`DATA_WIDTH-1:0] csr_rdata_i,  

    //to exe (reg write-back)
    output reg reg_we_o,
    output reg [`RDATA_WIDTH-1:0] reg_wdata_o,

    //to exe (csr write-back)
    output reg csr_we_o,
    output reg [`DATA_WIDTH-1:0] csr_wdata_o

);

    wire[6:0] opcode = inst_i[6:0];
    wire[2:0] funct3 = inst_i[14:12];
    wire[4:0] rs1 = inst_i[19:15];

    //zero-extended 5-bit immediate (CSRRxI)
    wire[`DATA_WIDTH-1:0] uimm = {27'b0, inst_i[19:15]};

    wire is_system = (opcode == `INST_TYPE_SYSTEM);

    always @(*) begin
        reg_we_o = `WRITE_DISABLE;
        reg_wdata_o = `ZERO;
        csr_we_o = `WRITE_DISABLE;
        csr_wdata_o = `ZERO;

        if ((rst_i == 1'b0) && (is_system == 1'b1)) begin
            reg_we_o = `WRITE_EN;
            reg_wdata_o = csr_rdata_i;

            case (funct3)
                `INST_CSRRW: begin
                    csr_we_o = `WRITE_EN;
                    csr_wdata_o = op1_i;
                end
                `INST_CSRRS: begin
                    csr_we_o = (rs1 != `ZERO_REG);
                    csr_wdata_o = (csr_rdata_i | op1_i);
                end
                `INST_CSRRC: begin
                    csr_we_o = (rs1 != `ZERO_REG);
                    csr_wdata_o = (csr_rdata_i & (~op1_i));
                end
                `INST_CSRRWI: begin
                    csr_we_o = `WRITE_EN;
                    csr_wdata_o = uimm;
                end
                `INST_CSRRSI: begin
                    csr_we_o = (uimm != `ZERO);
                    csr_wdata_o = (csr_rdata_i | uimm);
                end
                `INST_CSRRCI: begin
                    csr_we_o = (uimm != `ZERO);
                    csr_wdata_o = (csr_rdata_i & (~uimm));
                end
                default: begin
                    reg_we_o = `WRITE_DISABLE;
                    reg_wdata_o = `ZERO;
                    csr_we_o = `WRITE_DISABLE;
                    csr_wdata_o = `ZERO;
                end
            endcase
        end
    end
endmodule
