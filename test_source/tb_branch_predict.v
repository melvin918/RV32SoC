// tb_branch_predict.v : branch_predict unit test (run by `make bp`)
//   directed cases, then 20000 random updates compared with a simple model
`include "defines.v"
module tb_branch_predict;
    logic clk = 0, rst = 1;
    logic [31:0] pc = 0, tgt, upc = 0, utgt = 0;
    logic tk, uen = 0, utk = 0;
    int errs = 0, checks = 0;
    always #5 clk = ~clk;
    branch_predict u(.clk_i(clk), .rst_i(rst), .pc_i(pc), .pred_taken_o(tk), .pred_target_o(tgt),
        .upd_en_i(uen), .upd_pc_i(upc), .upd_taken_i(utk), .upd_target_i(utgt));
    task upd(logic en, logic [31:0] p, logic t, logic [31:0] g);
        @(negedge clk); uen = en; upc = p; utk = t; utgt = g;
        @(negedge clk); uen = 0;
    endtask
    task chk(string n, logic [31:0] p, logic t, logic [31:0] g);
        pc = p; #1; checks++;
        if (tk !== t || (t && tgt !== g)) begin errs++; $display("[FAIL] %s: taken %b target %h, expect %b %h", n, tk, tgt, t, g); end
    endtask
    // golden model for random test
    logic mv [0:63]; logic [31:0] mp [0:63]; logic [31:0] mg [0:63]; int mc [0:63];
    logic [31:0] rp, rg; logic rt, re; int i;
    initial begin
        repeat (2) @(negedge clk); rst = 0;
        chk("reset", 32'h100, 0, 0);
        upd(1, 32'h100, 1, 32'h80); chk("1 taken: 01->10", 32'h100, 1, 32'h80);
        chk("other index", 32'h104, 0, 0);
        chk("same index, other tag", 32'h200, 0, 0);
        chk("same index, high tag bit", 32'h8000_0100, 0, 0);
        upd(1, 32'h100, 0, 32'h0); chk("10->01", 32'h100, 0, 0);
        upd(1, 32'h100, 1, 32'h80); upd(1, 32'h100, 1, 32'h80); upd(1, 32'h100, 1, 32'h80); upd(1, 32'h100, 1, 32'h80);
        upd(1, 32'h100, 0, 32'hdead_0000); chk("saturate 11->10, target kept", 32'h100, 1, 32'h80);
        upd(1, 32'h100, 0, 0); chk("10->01 again", 32'h100, 0, 0);
        upd(1, 32'h100, 0, 0); upd(1, 32'h100, 0, 0); upd(1, 32'h100, 0, 0);
        upd(1, 32'h100, 1, 32'h80); chk("saturate 00->01", 32'h100, 0, 0);
        upd(1, 32'h100, 1, 32'h90); chk("new target", 32'h100, 1, 32'h90);
        upd(0, 32'h100, 1, 32'h44); chk("upd_en = 0", 32'h100, 1, 32'h90);
        upd(1, 32'h200, 1, 32'h300); chk("replaced", 32'h200, 1, 32'h300); chk("old one gone", 32'h100, 0, 0);
        upd(1, 32'h1fc, 1, 32'h4); chk("last index", 32'h1fc, 1, 32'h4);
        @(negedge clk); rst = 1; @(negedge clk); rst = 0; chk("reset again", 32'h200, 0, 0); chk("reset again 2", 32'h1fc, 0, 0);
        for (int k = 0; k < 64; k++) begin mv[k] = 0; mc[k] = 1; mp[k] = 0; mg[k] = 0; end
        for (int n = 0; n < 20000; n++) begin
            rp = {22'($urandom_range(3)), 8'($urandom), 2'b00}; rg = $urandom & ~32'h3; rt = 1'($urandom); re = ($urandom_range(3) != 0);
            upd(re, rp, rt, rg); i = int'(rp[7:2]);
            if (re) begin
                if (rt) begin mv[i] = 1; mp[i] = rp; mg[i] = rg; if (mc[i] < 3) mc[i]++; end
                else if (mc[i] > 0) mc[i]--;
            end
            rp = {22'($urandom_range(3)), 8'($urandom), 2'b00}; i = int'(rp[7:2]);
            if (n[0]) begin rp = mp[i]; end
            i = int'(rp[7:2]);
            chk("random", rp, mv[i] && mp[i] == rp && mc[i] >= 2, mg[i]);
            if (errs > 10) $finish;
        end
        if (errs == 0) $display("[PASS] tb_branch_predict: %0d checks", checks);
        else $display("[FAIL] tb_branch_predict: %0d errors", errs);
        $finish;
    end
endmodule
