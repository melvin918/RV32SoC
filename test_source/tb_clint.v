// tb_clint.v : CLINT unit test (run by `make clint`)
//   (a) reset values  (b) msip + mtime keeps ticking
//   (c) 64-bit carry + timer irq  (d) boundary cases, req_i = 0
module tb_clint;

    localparam logic [31:0] MSIP     = 32'h0200_0000;
    localparam logic [31:0] CMP_LO   = 32'h0200_4000;
    localparam logic [31:0] CMP_HI   = 32'h0200_4004;
    localparam logic [31:0] MTIME_LO = 32'h0200_BFF8;
    localparam logic [31:0] MTIME_HI = 32'h0200_BFFC;

    logic clk = 0, rst = 1, req = 1, we = 0;
    logic [31:0] addr = 0, wdata = 0, rdata;
    logic rvalid, err, tirq, sirq;
    logic [63:0] t0;
    int errs = 0;
    int n = 0;

    always #5 clk = ~clk;

    clint u (
        .clk_i (clk), .rst_i (rst),
        .req_i (req), .we_i (we), .be_i (4'hF),
        .addr_i (addr), .wdata_i (wdata),
        .rvalid_o (rvalid), .rdata_o (rdata), .err_o (err),
        .timer_irq_o (tirq), .software_irq_o (sirq)
    );

    task chk(string name, logic [63:0] got, logic [63:0] exp);
        n++;
        if (got !== exp) begin
            errs++;
            $display("[FAIL] %s: got %h, expect %h", name, got, exp);
        end
        else
            $display("[ ok ] %s", name);
    endtask

    // inputs change on negedge; the write takes effect on the next posedge
    task wr(input logic [31:0] a, input logic [31:0] d);
        addr = a; wdata = d; we = 1;
        @(negedge clk);
        we = 0;
    endtask

    task rd_chk(string name, input logic [31:0] a, input logic [31:0] exp);
        addr = a;
        #1 chk(name, {32'b0, rdata}, {32'b0, exp});
    endtask

    task chk_reset(string tag);
        chk({tag, " mtime = 0"}, u.mtime, 0);
        chk({tag, " mtimecmp = 0"}, u.mtimecmp, 0);
        chk({tag, " msip = 0"}, {63'b0, u.msip}, 0);
        chk({tag, " timer_irq = 0"}, {63'b0, tirq}, 0);
        chk({tag, " software_irq = 0"}, {63'b0, sirq}, 0);
    endtask

    initial begin
        repeat (3) @(negedge clk);
        chk_reset("(a) reset:");
        rst = 0;
        repeat (10) @(negedge clk);
        chk("(b) mtime +1 per clk", u.mtime, 10);

        // (b) msip / mtimecmp writes do not pause mtime
        t0 = u.mtime;
        wr(MSIP, 32'hFFFF_FFFF);
        chk("(b) msip = 1 -> irq high", {63'b0, sirq}, 1);
        chk("(b) mtime ticks on msip write", u.mtime, t0 + 1);
        rd_chk("(b) msip keeps bit 0 only", MSIP, 1);
        @(negedge clk);
        t0 = u.mtime;
        wr(MSIP, 0);
        chk("(b) msip = 0 -> irq low", {63'b0, sirq}, 0);
        chk("(b) mtime ticks on msip clear", u.mtime, t0 + 1);
        t0 = u.mtime;
        wr(CMP_HI, 32'h1);
        chk("(b) mtime ticks on mtimecmp hi write", u.mtime, t0 + 1);
        t0 = u.mtime;
        wr(CMP_LO, 32'h1);
        chk("(b) mtime ticks on mtimecmp lo write", u.mtime, t0 + 1);
        rd_chk("(b) read mtimecmp lo", CMP_LO, 1);
        rd_chk("(b) read mtimecmp hi", CMP_HI, 1);
        @(negedge clk);

        // (c) mtimecmp = 1_0000_0001, mtime = 0_FFFF_FFFE
        wr(MTIME_HI, 0);
        wr(MTIME_LO, 32'hFFFF_FFFE);
        chk("(c) mtime = 0_FFFFFFFE", u.mtime, 64'h0_FFFF_FFFE);
        chk("(c) irq low before carry", {63'b0, tirq}, 0);
        @(negedge clk);
        @(negedge clk);
        chk("(c) carry -> 1_00000000", u.mtime, 64'h1_0000_0000);
        chk("(c) irq low at mtimecmp - 1", {63'b0, tirq}, 0);
        rd_chk("(c) read mtime lo", MTIME_LO, 0);
        rd_chk("(c) read mtime hi", MTIME_HI, 1);
        @(negedge clk);
        chk("(c) irq high at mtime == mtimecmp", {63'b0, tirq}, 1);
        repeat (3) @(negedge clk);
        chk("(c) irq stays high (level)", {63'b0, tirq}, 1);
        wr(CMP_HI, 32'h2);
        chk("(c) larger mtimecmp clears irq", {63'b0, tirq}, 0);

        // (d) largest mtimecmp must not fire (subtract-and-test-bit-63 would)
        wr(CMP_HI, 32'hFFFF_FFFF);
        wr(CMP_LO, 32'hFFFF_FFFF);
        chk("(d) mtimecmp = all ones", u.mtimecmp, 64'hFFFF_FFFF_FFFF_FFFF);
        repeat (5) begin
            chk("(d) no irq with all-ones mtimecmp", {63'b0, tirq}, 0);
            @(negedge clk);
        end

        // (d) we_i without req_i changes nothing
        req = 0;
        #1 chk("(d) rvalid follows req", {63'b0, rvalid}, 0);
        @(negedge clk);
        t0 = u.mtime;
        wr(MSIP, 1);
        wr(CMP_LO, 32'h0);
        wr(CMP_HI, 32'h0);
        wr(MTIME_LO, 32'h0);
        wr(MTIME_HI, 32'h55);
        req = 1;
        chk("(d) req = 0: msip kept", {63'b0, u.msip}, 0);
        chk("(d) req = 0: mtimecmp kept", u.mtimecmp, 64'hFFFF_FFFF_FFFF_FFFF);
        chk("(d) req = 0: mtime only ticks", u.mtime, t0 + 5);

        // byte address inside a word (sb / lb), unmapped offset
        wr(CMP_LO + 1, 32'h1234_5678);
        rd_chk("unaligned address hits the word", CMP_LO + 3, 32'h1234_5678);
        rd_chk("unmapped offset reads 0", 32'h0200_1234, 0);
        chk("err_o = 0", {63'b0, err}, 0);
        @(negedge clk);

        // (a) again, from non-zero state with both irqs high
        wr(MSIP, 1);
        wr(CMP_HI, 0);
        wr(CMP_LO, 1);
        chk("both irqs high before reset", {62'b0, tirq, sirq}, 3);
        rst = 1;
        @(negedge clk);
        chk_reset("(a) re-reset:");

        if (errs == 0)
            $display("[PASS] tb_clint: %0d checks", n);
        else
            $display("[FAIL] tb_clint: %0d of %0d checks", errs, n);
        $finish;
    end

endmodule
