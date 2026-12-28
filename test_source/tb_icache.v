// tb_icache.v : icache unit test: directed cases, then random pc / latency / fence.i against
//   a plain memory (run by `make icache`)
`include "defines.v"
module tb_icache;
    logic clk = 0, rst = 1, req = 0, inval = 0, stall, mreq, mrv = 0;
    logic [31:0] pc = 0, inst, maddr, mdata;
    logic [31:0] m [4096];                       // 16 KiB = 4 x the cache
    int errs = 0, n = 0, hits = 0, under = 0, cut = 0, lat = 0, w, maxw = 0, refills = 0;
    always #5 clk = ~clk;
    icache u (.clk_i(clk), .rst_i(rst), .req_i(req), .addr_i(pc), .inst_o(inst), .stall_o(stall), .inval_i(inval),
              .mem_req_o(mreq), .mem_addr_o(maddr), .mem_rvalid_i(mrv), .mem_rdata_i(mdata));
    assign mdata = mrv ? m[maddr[13:2]] : 32'hDEAD_BEEF;
    task chk(string s, logic [31:0] g, logic [31:0] e);
        n++;
        if (g !== e) begin errs++; if (errs < 10) $display("[FAIL] %s: got %h, expect %h, pc %h t %0t", s, g, e, pc, $time); end
    endtask
    // memory protocol: a waiting request keeps its address
    logic pr = 0; logic [31:0] pa = 0;
    always @(posedge clk) begin
        if (!rst && pr && !(mreq && maddr == pa)) begin errs++; $display("[FAIL] address changed while waiting"); end
        pr <= mreq && !mrv; pa <= maddr;
        if (mreq && mrv && maddr[3:0] == 0) refills++;
    end
    task tk; @(negedge clk); mrv = 0; #1 mrv = mreq && ($urandom_range(lat) == 0); #1; endtask
    task get(logic [31:0] a, int exp_wait);     // fetch until not stalled
        req = 1; pc = a; w = 0; #1;
        while (stall && w < 200) begin tk; w++; end
        chk("inst", inst, m[a[13:2]]);
        if (exp_wait >= 0) chk("wait", w, exp_wait);
        tk; req = 0; #1;
    endtask
    initial begin
        for (int i = 0; i < 4096; i++) m[i] = $urandom;
        repeat (3) tk; rst = 0; tk;
        // directed, latency 0: miss = 1 + 4 clk, hit = 0
        get(32'h0000, 5); get(32'h0004, 0); get(32'h000C, 0); get(32'h0010, 5); get(32'h0000, 0);
        get(32'h0FF8, 5); get(32'h1000, 5); get(32'h0000, 5); get(32'h0014, 0);
        req = 0; pc = 32'h2000; #1 chk("no req: no stall", {31'b0, stall}, 0); tk; chk("no req: no refill", {31'b0, mreq}, 0);
        // pc leaves during a refill: the old line still completes, the new pc is served at once if it hits
        req = 1; pc = 32'h2020; #1; tk; tk; pc = 32'h0014; #1 chk("hit under refill", {31'b0, stall}, 0); chk("its inst", inst, m[5]);
        repeat (4) tk; get(32'h202C, 0); get(32'h0014, 0);
        // fence.i with new code at every clk of a refill
        for (int k = 0; k < 7; k++) begin
            req = 1; pc = 32'h3040 + 32'h40 * k; #1;
            repeat (k) tk;
            @(posedge clk); #1; 
            for (int j = 0; j < 4096; j++) m[j] = $urandom;
            @(negedge clk); inval = 1; #1 mrv = mreq; @(posedge clk); #1 inval = 0; @(negedge clk); #1 mrv = mreq; #1;
            get(32'h3040 + 32'h40 * k, -1); get(32'h304C + 32'h40 * k, 0); get(32'h0014, -1);
        end
        // random
        for (int i = 0; i < 200000; i++) begin
            if (i % 5000 == 0) lat = $urandom_range(6);
            
            if (!stall || $urandom_range(39) == 0) begin
                w = 0;
                if (stall) cut++;
                req = $urandom_range(15) != 0;
                case ($urandom_range(7))
                    0: pc = {18'b0, 12'($urandom), 2'b0};
                    1, 2: pc = {18'b0, 2'($urandom), 6'b0, 4'($urandom), 2'b0};
                    default: pc = (pc + 4) & 32'h3FFC;
                endcase
            end
            // new code + fence.i in the same clk (the store reaches memory at the same edge)
            inval = ($urandom_range(300) == 0); if (inval) req = 0;
            #1;
            if (req && !stall) begin chk("random inst", inst, m[pc[13:2]]); hits++; if (mreq) under++; end
            w = (req && stall) ? w + 1 : 0; if (w > maxw) maxw = w;
            if (inval) begin @(posedge clk); #1; for (int j = 0; j < 4096; j++) m[j] = m[j] * 32'h41C64E6D + 32'd12345; end
            tk; inval = 0; #1;
        end
        chk("stall always ends", {31'b0, maxw < 200}, 1);
        $display("       fetches %0d, under a refill %0d, pc changed while stalled %0d, refills %0d", hits, under, cut, refills);
        if (errs == 0) $display("[PASS] tb_icache: %0d checks", n); else $display("[FAIL] tb_icache: %0d of %0d", errs, n);
        $finish;
    end
endmodule
