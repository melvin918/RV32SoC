// tb_csr.v : csr.v unit test, interrupt interface (run by `make csr`)
`include "defines.v"

module tb_csr;

    logic clk = 0, rst = 1;
    logic [11:0] raddr = 0, waddr = 0;
    logic [31:0] rdata, wdata = 0;
    logic we = 0;
    logic irq_t = 0, irq_s = 0, irq_e = 0;
    logic enter = 0, ret = 0, itype = 0;
    logic [31:0] epc = 0, tval = 0;
    logic [3:0] cause = 0;
    logic mie_o, pe, ps, pt;
    logic [31:0] mtvec, mepc;
    int errs = 0;
    int n = 0;

    always #5 clk = ~clk;

    csr u (
        .clk_i (clk), .rst_i (rst),
        .raddr_i (raddr), .rdata_o (rdata),
        .we_i (we), .waddr_i (waddr), .wdata_i (wdata),
        .instret_incr_i (1'b0), .mem_instret_incr_i (1'b0),
        .irq_timer_i (irq_t), .irq_software_i (irq_s), .irq_external_i (irq_e),
        .trap_enter_i (enter), .trap_return_i (ret), .epc_i (epc),
        .interrupt_type_i (itype), .cause_i (cause), .mtval_i (tval),
        .mstatus_mie_o (mie_o), .irq_external_pending_o (pe),
        .irq_software_pending_o (ps), .irq_timer_pending_o (pt),
        .mtvec_o (mtvec), .mepc_o (mepc)
    );

    task chk(string name, logic [31:0] got, logic [31:0] exp);
        n++;
        if (got !== exp) begin
            errs++;
            $display("[FAIL] %s: got %h, expect %h", name, got, exp);
        end
    endtask

    task rd(string name, input logic [11:0] a, input logic [31:0] exp);
        raddr = a;
        #1 chk(name, rdata, exp);
    endtask

    task tick;
        @(negedge clk);
        we = 0; enter = 0; ret = 0;
    endtask

    // write; also check the value seen in the same cycle (WB->EXE bypass)
    task wr(string name, input logic [11:0] a, input logic [31:0] d, input logic [31:0] exp);
        we = 1; waddr = a; wdata = d;
        rd({name, " (bypass)"}, a, exp);
        tick();
        rd({name, " (stored)"}, a, exp);
    endtask

    initial begin
        repeat (2) @(negedge clk);
        rst = 0;
        rd("reset mstatus: MPP = 11", `CSR_MSTATUS_ADDR, 32'h0000_1800);
        chk("reset MIE = 0", {31'b0, mie_o}, 0);

        // fixed bits
        wr("mstatus = all ones", `CSR_MSTATUS_ADDR, 32'hFFFF_FFFF, 32'h0000_1888);
        wr("mstatus = 0", `CSR_MSTATUS_ADDR, 32'h0, 32'h0000_1800);
        wr("mie", `CSR_MIE_ADDR, 32'hFFFF_FFFF, 32'h0000_0888);
        wr("mepc aligned", `CSR_MEPC_ADDR, 32'h1234_5677, 32'h1234_5674);
        wr("mcause full width", `CSR_MCAUSE_ADDR, 32'hA5A5_A5A5, 32'hA5A5_A5A5);
        wr("mtvec", `CSR_MTVEC_ADDR, 32'h0000_0401, 32'h0000_0400);   // mode bits stay 0 (direct)
        wr("mip read-only", `CSR_MIP_ADDR, 32'hFFFF_FFFF, 32'h0);

        // mip mirrors the lines, pending = mip & mie
        irq_s = 1; rd("mip.MSIP", `CSR_MIP_ADDR, 32'h008);
        chk("pending S", {29'b0, pe, ps, pt}, 3'b010);
        irq_s = 0; irq_t = 1; rd("mip.MTIP", `CSR_MIP_ADDR, 32'h080);
        chk("pending T", {29'b0, pe, ps, pt}, 3'b001);
        irq_t = 0; irq_e = 1; rd("mip.MEIP", `CSR_MIP_ADDR, 32'h800);
        chk("pending E", {29'b0, pe, ps, pt}, 3'b100);
        irq_t = 1; irq_s = 1;
        we = 1; waddr = `CSR_MIE_ADDR; wdata = 32'h080;
        #1 chk("mie write in WB masks at once", {29'b0, pe, ps, pt}, 3'b001);
        tick();

        // trap entry
        wr("MIE = 1", `CSR_MSTATUS_ADDR, 32'h8, 32'h1808);
        repeat (3) tick();
        rd("mstatus holds", `CSR_MSTATUS_ADDR, 32'h1808);
        enter = 1; epc = 32'h0000_0107; itype = 1; cause = 4'd7; tval = 32'hCAFE;
        tick();
        rd("enter: MPIE = MIE, MIE = 0", `CSR_MSTATUS_ADDR, 32'h1880);
        rd("enter: mepc aligned", `CSR_MEPC_ADDR, 32'h0000_0104);
        rd("enter: mcause, rem cleared", `CSR_MCAUSE_ADDR, 32'h8000_0007);
        rd("enter: mtval", `CSR_MTVAL_ADDR, 32'hCAFE);
        ret = 1; tick();
        rd("mret: MIE = MPIE, MPIE = 1", `CSR_MSTATUS_ADDR, 32'h1888);
        wr("MPIE = 0", `CSR_MSTATUS_ADDR, 32'h8, 32'h1808);
        ret = 1; tick();
        rd("mret with MPIE = 0", `CSR_MSTATUS_ADDR, 32'h1880);

        // older csr write in WB, trap / mret in MEM, same edge
        we = 1; waddr = `CSR_MSTATUS_ADDR; wdata = 32'h8;
        enter = 1; itype = 0; cause = 4'd11; epc = 32'h200;
        #1 chk("mstatus write in WB -> MIE seen", {31'b0, mie_o}, 1);
        tick();
        rd("enter after mstatus write", `CSR_MSTATUS_ADDR, 32'h1880);
        rd("mcause ecall", `CSR_MCAUSE_ADDR, 32'd11);
        we = 1; waddr = `CSR_MEPC_ADDR; wdata = 32'h999;
        enter = 1; epc = 32'h300;
        tick();
        rd("trap epc wins over older mepc write", `CSR_MEPC_ADDR, 32'h300);
        we = 1; waddr = `CSR_MSCRATCH_ADDR; wdata = 32'h55;
        enter = 1;
        tick();
        rd("older mscratch write kept", `CSR_MSCRATCH_ADDR, 32'h55);
        we = 1; waddr = `CSR_MEPC_ADDR; wdata = 32'h443;
        #1 chk("mepc_o bypass for mret", mepc, 32'h440);
        tick();
        we = 1; waddr = `CSR_MTVEC_ADDR; wdata = 32'h800;
        #1 chk("mtvec_o bypass", mtvec, 32'h800);
        tick();

        if (errs == 0)
            $display("[PASS] tb_csr: %0d checks", n);
        else
            $display("[FAIL] tb_csr: %0d of %0d checks", errs, n);
        $finish;
    end

endmodule
