// tb_dcache.v : dcache unit test (run by `make dcache`)
//   gold = what the program must see, m = main memory behind the cache
`include "defines.v"
module tb_dcache;
    logic clk = 0, rst = 1, req = 0, we = 0, err, stall, clean = 0, cdone;
    logic [3:0] be = 0, mbe;
    logic [31:0] a = 0, wd = 0, rd, ma, mwd, mrd;
    logic mreq, mwe, mrv = 0, merr;
    logic [31:0] m [4096], gold [4096];              // 16 KiB = 4 x the cache
    logic [31:0] io = 0;                             // MMIO: every read or write adds 1
    int errs = 0, n = 0, lat = 0, w, io_ops = 0, wbs = 0, fills = 0, kills = 0, cleans = 0, ops = 0;
    always #5 clk = ~clk;
    dcache u (.clk_i(clk), .rst_i(rst), .req_i(req), .we_i(we), .be_i(be), .addr_i(a), .wdata_i(wd), .rdata_o(rd), .err_o(err), .stall_o(stall),
              .clean_i(clean), .clean_done_o(cdone), .mem_req_o(mreq), .mem_we_o(mwe), .mem_be_o(mbe), .mem_addr_o(ma), .mem_wdata_o(mwd),
              .mem_rvalid_i(mrv), .mem_rdata_i(mrd), .mem_err_i(merr));
    wire is_ram = ma < 32'h0020_0000;
    assign merr = (ma[31:28] == 4'h4);
    assign mrd = !is_ram ? io : (mrv ? m[ma[13:2]] : 32'hDEAD_BEEF);
    task chk(string s, logic [31:0] g, logic [31:0] e);
        n++;
        if (g !== e) begin errs++; if (errs < 10) $display("[FAIL] %s: got %h, expect %h, addr %h t %0t", s, g, e, a, $time); end
    endtask
    logic pr = 0; logic [69:0] pv = 0;
    always @(posedge clk) if (!rst) begin
        if (pr && !(mreq && {mwe, mbe, ma, mwd} == pv[68:0])) begin errs++; if (errs < 10) $display("[FAIL] request changed while waiting"); end
        pr <= mreq && is_ram && !mrv; pv <= {1'b0, mwe, mbe, ma, mwe ? mwd : mwd};
        if (mreq && is_ram && mrv) begin
            if (mwe) begin m[ma[13:2]] <= mwd; if (ma[3:2] == 0) wbs++; if (mbe != 4'hF) errs++; end
            else if (ma[3:2] == 0) fills++;
        end
        if (mreq && !is_ram) io <= io + 1;
    end
    task tk; @(negedge clk); mrv = 0; #1 mrv = mreq && is_ram && ($urandom_range(lat) == 0); #1; endtask
    // one access; kill > 0: a trap drops it after that many stalled clk
    task acc(logic wr, logic [3:0] b, logic [31:0] ad, logic [31:0] d, int exp_wait, int kill);
        logic [31:0] io0;
        ops++; req = 1; we = wr; be = b; a = ad; wd = d; w = 0; io0 = io; #1;
        while (stall && w < 3000 && !(kill > 0 && w == kill)) begin tk; w++; end
        if (stall) begin
            if (kill == 0) chk("stall ends", 1, 0);
            kills++; req = 0; we = $urandom; #1; repeat ($urandom_range(2)) tk;
        end
        else begin
            if (exp_wait >= 0) chk("wait", w, exp_wait);
            chk("err", {31'b0, err}, {31'b0, ad[31:28] == 4'h4});
            if (ad < 32'h0020_0000) begin
                if (!wr) chk("load", rd, gold[ad[13:2]]);
                else for (int i = 0; i < 4; i++) if (b[i]) gold[ad[13:2]][8*i +: 8] = d[8*i +: 8];
            end
            else begin if (!wr) chk("mmio read", rd, io0); io_ops++; end
            tk; req = 0; #1;
        end
    endtask
    task do_clean;                                   // fence.i waits in EXE until clean_done
        int bad; bad = 0; cleans++; clean = 1; w = 0; #1;
        while (!cdone && w < 60000) begin tk; w++; end
        for (int i = 0; i < 4096; i++) if (m[i] !== gold[i]) bad++;
        chk("memory after clean", bad, 0); tk; clean = 0; #1; chk("done is 1 clk", {31'b0, cdone}, 0);
    endtask
    int wb0, f0;
    logic [31:0] ra;
    initial begin
        for (int i = 0; i < 4096; i++) begin m[i] = $urandom; gold[i] = m[i]; end
        repeat (3) tk; rst = 0; tk;
        // directed, latency 0
        acc(0, 15, 32'h0000, 0, 5, 0); acc(0, 15, 32'h000C, 0, 0, 0);            // miss 1 + 4, hit 0
        acc(1, 15, 32'h0004, 32'h11223344, 0, 0); acc(1, 4'b0010, 32'h0004, 32'h0000AA00, 0, 0);
        acc(0, 15, 32'h0004, 0, 0, 0); chk("not in memory yet", {31'b0, m[1] != 32'h1122AA44}, 1);
        acc(0, 15, 32'h1000, 0, 9, 0); chk("written back", m[1], 32'h1122AA44);  // dirty victim: + 4
        wb0 = wbs; acc(0, 15, 32'h2000, 0, 5, 0); chk("clean victim: no write", wbs, wb0);
        acc(1, 4'b1100, 32'h3018, 32'hBEEF0000, 5, 0); acc(0, 15, 32'h3018, 0, 0, 0);  // write allocate
        f0 = fills; acc(0, 15, 32'h1000_0004, 0, 0, 0); acc(1, 15, 32'h1000_0004, 5, 0, 0); acc(0, 15, 32'h1000_0004, 0, 0, 0);
        chk("mmio: no refill", fills, f0); chk("mmio: once each", io, 3);
        acc(0, 15, 32'h4000_0000, 0, 0, 0); io_ops = io;
        do_clean; wb0 = wbs; do_clean; chk("second clean: nothing dirty", wbs, wb0); chk("clean of a clean cache", w, 257);
        acc(0, 15, 32'h3018, 0, 0, 0);                                           // clean keeps the lines
        // random
        for (int i = 0; i < 60000; i++) begin
            if (i % 2000 == 0) lat = $urandom_range(5);
            case ($urandom_range(15))
                0: ra = 32'h1000_0000 + {$urandom_range(255), 2'b0};
                1, 2, 3: ra = {18'b0, 12'($urandom), 2'b0};
                4, 5, 6, 7, 8: ra = {18'b0, 2'($urandom), 6'b0, 4'($urandom), 2'b0};
                default: ra = (ra & 32'h3FF0) | {28'b0, 2'($urandom), 2'b0};
            endcase
            acc($urandom, 4'($urandom), ra, $urandom, -1, ($urandom_range(5) == 0) ? $urandom_range(12, 1) : 0);
            if ($urandom_range(3) == 0) tk;
            if ($urandom_range(1500) == 0) do_clean;
        end
        do_clean; chk("mmio: once each (random)", io, io_ops);
        $display("       accesses %0d, killed %0d, refills %0d, write backs %0d, cleans %0d", ops, kills, fills, wbs, cleans);
        if (errs == 0) $display("[PASS] tb_dcache: %0d checks", n); else $display("[FAIL] tb_dcache: %0d of %0d", errs, n);
        $finish;
    end
endmodule
