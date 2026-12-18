// tb_exe_system_type.v : unit test of exe_system_type (csr_we / csr_wdata / reg_wdata)
//   run : make csr   (verilator --binary)
//   checks (b) directly: CSRRS/CSRRC with rs1 == x0 and CSRRSI/CSRRCI with uimm == 0
//   must give csr_we_o == 0 (not visible from software, since wdata == old value)
`include "defines.v"

module tb_exe_system_type;

    reg rst;
    reg [`DATA_WIDTH-1:0] inst;
    reg [`RDATA_WIDTH-1:0] op1;
    reg [`DATA_WIDTH-1:0] csr_rdata;

    wire reg_we;
    wire [`RDATA_WIDTH-1:0] reg_wdata;
    wire csr_we;
    wire [`DATA_WIDTH-1:0] csr_wdata;

    integer errors = 0;

    exe_system_type dut (
        .rst_i(rst),
        .inst_i(inst),
        .op1_i(op1),
        .csr_rdata_i(csr_rdata),
        .reg_we_o(reg_we),
        .reg_wdata_o(reg_wdata),
        .csr_we_o(csr_we),
        .csr_wdata_o(csr_wdata)
    );

    // inst = {csr[11:0], rs1/uimm[4:0], funct3, rd = x10, opcode}
    function [31:0] mk;
        input [2:0] f3;
        input [4:0] rs1;
        begin
            mk = {12'h340, rs1, f3, 5'd10, `INST_TYPE_SYSTEM};
        end
    endfunction

    task check;
        input [8*24-1:0] name;
        input [2:0] f3;
        input [4:0] rs1;
        input [31:0] v_op1;
        input exp_reg_we;
        input exp_csr_we;
        input [31:0] exp_csr_wdata;
        begin
            inst = mk(f3, rs1);
            op1 = v_op1;
            #1;
            if ((reg_we !== exp_reg_we) || (reg_wdata !== csr_rdata) && exp_reg_we ||
                (csr_we !== exp_csr_we) || (exp_csr_we && (csr_wdata !== exp_csr_wdata))) begin
                $display("[FAIL] %0s : reg_we=%b reg_wdata=%h csr_we=%b csr_wdata=%h (exp csr_we=%b wdata=%h)",
                         name, reg_we, reg_wdata, csr_we, csr_wdata, exp_csr_we, exp_csr_wdata);
                errors = errors + 1;
            end
            else
                $display("[ ok ] %0s", name);
        end
    endtask

    initial begin
        rst = 1'b0;
        csr_rdata = 32'h0000_00F0;

        //            name                 funct3        rs1   op1          reg_we csr_we wdata
        check("CSRRW  rs1=x5",          `INST_CSRRW,  5'd5, 32'h0000_000F, 1'b1, 1'b1, 32'h0000_000F);
        check("CSRRW  rs1=x0 (writes)", `INST_CSRRW,  5'd0, 32'h0000_0000, 1'b1, 1'b1, 32'h0000_0000);
        check("CSRRS  rs1=x5",          `INST_CSRRS,  5'd5, 32'h0000_000F, 1'b1, 1'b1, 32'h0000_00FF);
        check("CSRRS  rs1=x0",          `INST_CSRRS,  5'd0, 32'h0000_0000, 1'b1, 1'b0, 32'h0);
        check("CSRRC  rs1=x5",          `INST_CSRRC,  5'd5, 32'h0000_0030, 1'b1, 1'b1, 32'h0000_00C0);
        check("CSRRC  rs1=x0",          `INST_CSRRC,  5'd0, 32'h0000_0000, 1'b1, 1'b0, 32'h0);
        check("CSRRWI uimm=0 (writes)", `INST_CSRRWI, 5'd0, 32'h0000_0000, 1'b1, 1'b1, 32'h0000_0000);
        check("CSRRWI uimm=21",         `INST_CSRRWI, 5'd21, 32'h0,        1'b1, 1'b1, 32'h0000_0015);
        check("CSRRSI uimm=10",         `INST_CSRRSI, 5'd10, 32'h0,        1'b1, 1'b1, 32'h0000_00FA);
        check("CSRRSI uimm=0",          `INST_CSRRSI, 5'd0, 32'h0,         1'b1, 1'b0, 32'h0);
        check("CSRRCI uimm=16",         `INST_CSRRCI, 5'd16, 32'h0,        1'b1, 1'b1, 32'h0000_00E0);
        check("CSRRCI uimm=0",          `INST_CSRRCI, 5'd0, 32'h0,         1'b1, 1'b0, 32'h0);
        check("ECALL (funct3=000)",     3'b000,       5'd0, 32'h0,         1'b0, 1'b0, 32'h0);

        rst = 1'b1;
        check("reset",                  `INST_CSRRW,  5'd5, 32'h0000_000F, 1'b0, 1'b0, 32'h0);

        if (errors == 0)
            $display("[PASS] tb_exe_system_type");
        else
            $display("[FAIL] tb_exe_system_type : %0d error(s)", errors);
        $finish;
    end

endmodule
