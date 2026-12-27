// tb_timer.v : timer unit test (run by `make gptimer`)
`include "defines.v"
module tb_timer;
    logic clk = 0, rst = 1, req = 0, we = 0, rv, err, irq;
    logic [31:0] a = 0, wd = 0, rd;
    int errs = 0, n = 0, k;
    localparam CTRL = 0, PRE = 4, PER = 8, CNT = 12, IP = 16;
    always #5 clk = ~clk;
    timer u (.clk_i(clk), .rst_i(rst), .req_i(req), .we_i(we), .be_i(4'hF), .addr_i(a), .wdata_i(wd),
             .rvalid_o(rv), .rdata_o(rd), .err_o(err), .irq_o(irq));
    task chk(string s, logic [31:0] g, logic [31:0] e);
        n++;
        if (g !== e) begin errs++; $display("[FAIL] %s: got %h, expect %h", s, g, e); end
    endtask
    task wr(logic [31:0] x, logic [31:0] d); req = 1; we = 1; a = 32'h1000_1000 + x; wd = d; @(negedge clk); req = 0; we = 0; endtask
    // look without using a clock
    task rdc(string s, logic [31:0] x, logic [31:0] e); req = 1; we = 0; a = 32'h1000_1000 + x; #1 chk(s, rd, e); req = 0; endtask
    task tk(int c); repeat (c) @(negedge clk); endtask
    task wait_irq(output int c); c = 0; while (!irq && c < 1000) begin tk(1); c++; end endtask
    initial begin
        tk(3); rst = 0;
        rdc("reset CTRL", CTRL, 0); rdc("reset PRE", PRE, 0); rdc("reset PERIOD", PER, 32'hFFFF_FFFF); rdc("reset COUNT", CNT, 0); rdc("reset IP", IP, 0);
        wr(PRE, 32'hABCD_0002); rdc("PRE 16 bits", PRE, 2);
        wr(PER, 4); rdc("PERIOD", PER, 4);
        tk(20); rdc("stopped: no count", CNT, 0);
        req = 0; we = 1; a = 32'h1000_1008; wd = 9; tk(1); we = 0; rdc("we without req", PER, 4);
        // periodic: (2+1)*(4+1) = 15 clk
        wr(CTRL, 3); rdc("CTRL", CTRL, 3);
        tk(2); rdc("before 1st tick", CNT, 0); tk(1); rdc("1st tick after 3 clk", CNT, 1); tk(3); rdc("2nd tick", CNT, 2);
        wait_irq(k); chk("1st event at 15 clk", k, 9); rdc("COUNT wraps", CNT, 0); rdc("still running", CTRL, 3);
        wr(IP, 0); chk("write 0 keeps", irq, 1); wr(IP, 1); chk("write 1 clears", irq, 0);
        wait_irq(k); chk("period stays 15", k, 13);
        tk(14); wr(IP, 1); chk("event and clear in the same clk: set wins", irq, 1);
        wr(IP, 1); wait_irq(k); chk("no drift", k, 14);
        // ie off
        wr(CTRL, 1); chk("IE = 0: silent", irq, 0); rdc("IP still there", IP, 1); wr(IP, 1); tk(40); chk("silent", irq, 0); rdc("recorded", IP, 1);
        // pause
        wr(CTRL, 0); wr(IP, 1); wr(CNT, 3); tk(20); rdc("paused", CNT, 3);
        wr(CTRL, 3); wait_irq(k); chk("resume: 2 ticks left", k, 6);
        // one shot
        wr(CTRL, 0); wr(IP, 1); wr(CNT, 0); wr(PRE, 0); wr(PER, 9); wr(CTRL, 7);
        wait_irq(k); chk("one shot after 10", k, 10); rdc("stopped itself", CTRL, 6); wr(IP, 1); tk(50); chk("only once", irq, 0); rdc("COUNT 0", CNT, 0);
        wr(CTRL, 7); wait_irq(k); chk("start again", k, 10);
        // software write wins over the self stop
        wr(IP, 1); wr(CTRL, 7); tk(9); wr(CTRL, 7); rdc("CTRL write wins", CTRL, 7); wr(CTRL, 0);
        // smaller PERIOD while COUNT is already past it
        wr(IP, 1); wr(PER, 100); wr(CNT, 0); wr(CTRL, 3); tk(50); wr(PER, 5); wait_irq(k); chk("PERIOD made smaller", k, 1);
        // fastest
        wr(CTRL, 0); wr(PER, 0); wr(IP, 1); wr(CTRL, 3); wait_irq(k); chk("PERIOD = 0", k, 1);
        if (errs == 0) $display("[PASS] tb_timer: %0d checks", n); else $display("[FAIL] tb_timer: %0d of %0d", errs, n);
        $finish;
    end
endmodule
