// tb_boot_rom.v : boot rom unit test (run by `make bootrom`, which writes pattern.hex)
//   word i (0 ~ 999) = 32'hA000_0000 + (i * 98765) mod 2^28, the last 24 words are not in the file
`include "defines.v"
module tb_boot_rom;
    logic ce = 0, req = 0, we = 0, rv, err;
    logic [31:0] pc = 0, a = 0, inst, rd;
    int errs = 0, n = 0;
    boot_rom #(.SizeBytes(4096), .InitFile("obj_dir_bootrom_unit/pattern.hex")) u (
        .inst_ce_i(ce), .pc_i(pc), .inst_o(inst), .req_i(req), .we_i(we), .addr_i(a),
        .rvalid_o(rv), .rdata_o(rd), .err_o(err));
    function logic [31:0] exp(int i);
        return (i < 1000) ? 32'hA000_0000 + 32'((i * 98765) % (1 << 28)) : 32'h0;
    endfunction
    task chk(string s, logic [31:0] g, logic [31:0] e);
        n++;
        if (g !== e) begin errs++; $display("[FAIL] %s: got %h, expect %h", s, g, e); end
    endtask
    initial begin
        // both ports at the same time, at different addresses; the other address bits do not matter
        for (int i = 0; i < 1024; i++) begin
            ce = 1; req = 1; we = 0;
            pc = 32'h2000_0000 + 4 * i;
            a = 32'h2000_0000 + 4 * (1023 - i) + (i % 4);
            #1;
            chk("inst port", inst, exp(i));
            chk("data port", rd, exp(1023 - i));
            chk("read: no error", {30'b0, rv, err}, 32'b10);
        end
        ce = 0; pc = 32'h2000_0004; #1 chk("ce = 0", inst, 0);
        req = 0; #1 chk("no request", {30'b0, rv, err}, 0);
        // writes: error every time, contents stay
        for (int i = 0; i < 1024; i++) begin
            req = 1; we = 1; a = 32'h2000_0000 + 4 * i; #1;
            chk("write: error", {30'b0, rv, err}, 32'b11);
        end
        // err must not depend on req (req is gated by the trap that err causes)
        req = 0; #1 chk("err without req", {31'b0, err}, 1);
        we = 0; req = 1; ce = 1;
        for (int i = 0; i < 1024; i++) begin
            a = 32'h2000_0000 + 4 * i; pc = a; #1;
            chk("after writes, data", rd, exp(i));
            chk("after writes, inst", inst, exp(i));
        end
        if (errs == 0) $display("[PASS] tb_boot_rom: %0d checks", n); else $display("[FAIL] tb_boot_rom: %0d of %0d", errs, n);
        $finish;
    end
endmodule
