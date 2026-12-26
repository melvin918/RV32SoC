// tb_sys_pipe.v : ecall / mret decode, pc + flag transport to MEM (run by `make csr`)
//   the valid insts seen in MEM must be exactly the list in expect_inst(), in order.
//   decode / transport only: interrupt_ctrl is replaced by the stub below,
//   real traps are covered by trap_test.S (`make trap`).
`include "defines.v"

module tb_sys_pipe;

    logic clk = 0, rst = 1;
    logic ce, req, dwe;
    logic [31:0] pc, inst, daddr, dwdata;
    logic [3:0] be;
    logic [31:0] rom [0:31];
    int errs = 0;
    int k = 0;
    int cyc = 0;
    int first = 0;
    int last = 0;

    always #5 clk = ~clk;
    assign inst = ce ? rom[pc[6:2]] : 32'h0;

    core_top u (
        .clk_i (clk), .rst_i (rst),
        .irq_timer_i (1'b0), .irq_software_i (1'b0), .irq_external_i (1'b0),
        .instr_rdata_i (inst), .instr_ce_o (ce), .instr_addr_o (pc),
        .data_rdata_i (32'h0), .data_err_i (1'b0), .data_req_o (req), .data_we_o (dwe),
        .data_be_o (be), .data_addr_o (daddr), .data_wdata_o (dwdata)
    );

    localparam int N = 13;
    localparam logic [31:0] NONE = 0, MRET = 1 << `EXC_MRET, ECALL = 1 << `EXC_ECALL;
    localparam logic [31:0] EBREAK = 1 << `EXC_EBREAK, ILLEGAL = 1 << `EXC_ILLEGAL;
    logic [31:0] e_pc [0:N-1];
    logic [31:0] e_flag [0:N-1];         // exception bus

    task expect_inst(int i, logic [31:0] p, logic [31:0] f);
        e_pc[i] = p; e_flag[i] = f;
    endtask

    initial begin
        for (int i = 0; i < 32; i++) rom[i] = `NOP;
        rom[0]  = 32'h0000_0073;  // 00 ecall
        rom[1]  = 32'h0000_000F;  // 04 fence       (runs as nop, pc must survive)
        rom[2]  = 32'h0000_2283;  // 08 lw x5,0(x0)
        rom[3]  = 32'h0012_8313;  // 0c addi x6,x5,1  -> 1 load-use bubble
        rom[4]  = 32'h0000_2103;  // 10 lw x2,0(x0)
        rom[5]  = 32'h3020_0073;  // 14 mret        (bits [24:20] = 2: no false stall)
        rom[6]  = 32'h0000_0663;  // 18 beq x0,x0,+12
        rom[7]  = 32'h0000_0073;  // 1c ecall       (flushed)
        rom[8]  = 32'h3020_0073;  // 20 mret        (flushed)
        rom[9]  = 32'h0010_0073;  // 24 ebreak
        rom[10] = 32'h1050_0073;  // 28 wfi         (not mret)
        rom[11] = 32'h0000_22F3;  // 2c csrrs x5,0x000,x0 (no such csr)
        rom[12] = 32'h0000_00F3;  // 30 ecall with rd = x1 (not a legal ecall)
        rom[13] = 32'h0000_0073;  // 34 ecall
        rom[14] = 32'h3020_0073;  // 38 mret, back to back

        expect_inst(0,  32'h00, ECALL);
        expect_inst(1,  32'h04, NONE);
        expect_inst(2,  32'h08, NONE);
        expect_inst(3,  32'h0c, NONE);
        expect_inst(4,  32'h10, NONE);
        expect_inst(5,  32'h14, MRET);
        expect_inst(6,  32'h18, NONE);
        expect_inst(7,  32'h24, EBREAK);
        expect_inst(8,  32'h28, NONE);
        expect_inst(9,  32'h2c, ILLEGAL);
        expect_inst(10, 32'h30, ILLEGAL);
        expect_inst(11, 32'h34, ECALL);
        expect_inst(12, 32'h38, MRET);

        repeat (3) @(negedge clk);
        rst = 0;
        while ((k < N) && (cyc < 100)) begin
            @(negedge clk);
            cyc++;
            if (u.mem_inst_valid_o) begin
                if (k == 0) first = cyc;
                last = cyc;
                if ((u.mem_inst_addr_o !== e_pc[k]) || (u.mem_exception_o !== e_flag[k])) begin
                    errs++;
                    $display("[FAIL] inst %0d: pc %h exception %h, expect pc %h exception %h",
                             k, u.mem_inst_addr_o, u.mem_exception_o, e_pc[k], e_flag[k]);
                end
                if ((e_flag[k] != 0) && ((u.mem_reg_we_o && (u.mem_reg_waddr_o != 0)) || u.mem_csr_we_o || dwe)) begin
                    errs++;
                    $display("[FAIL] inst %0d: inst with an exception writes something", k);
                end
                k++;
            end
            else if (u.mem_exception_o !== 32'h0) begin
                errs++;
                $display("[FAIL] flag set on a bubble");
            end
        end

        if (k != N) begin
            errs++;
            $display("[FAIL] only %0d of %0d insts reached MEM", k, N);
        end
        // 1 load-use bubble + 2 branch-flush bubbles, nothing else
        if (last - first != N - 1 + 3) begin
            errs++;
            $display("[FAIL] %0d cycles, expect %0d", last - first, N - 1 + 3);
        end

        if (errs == 0)
            $display("[PASS] tb_sys_pipe: %0d insts", N);
        else
            $display("[FAIL] tb_sys_pipe: %0d errors", errs);
        $finish;
    end

endmodule

// stub : same ports as Veri_Src/interrupt_ctrl.v, never traps
module interrupt_ctrl (
    input logic inst_valid_i,
    input logic [`ADDR_WIDTH-1:0] inst_addr_i,
    input logic [`DATA_WIDTH-1:0] exception_i,
    input logic [`DATA_WIDTH-1:0] exception_val_i,
    input logic mstatus_mie_i,
    input logic irq_external_pending_i,
    input logic irq_software_pending_i,
    input logic irq_timer_pending_i,
    input logic [`DATA_WIDTH-1:0] mtvec_i,
    input logic [`ADDR_WIDTH-1:0] mepc_i,
    output logic trap_enter_o,
    output logic trap_return_o,
    output logic [`ADDR_WIDTH-1:0] epc_o,
    output logic interrupt_type_o,
    output logic [3:0] cause_o,
    output logic [`DATA_WIDTH-1:0] mtval_o,
    output logic flush_o,
    output logic [`ADDR_WIDTH-1:0] new_pc_o
);
    assign trap_enter_o = '0;
    assign trap_return_o = '0;
    assign epc_o = '0;
    assign interrupt_type_o = '0;
    assign cause_o = '0;
    assign mtval_o = '0;
    assign flush_o = '0;
    assign new_pc_o = '0;
endmodule
