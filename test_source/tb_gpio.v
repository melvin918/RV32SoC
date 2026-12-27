// tb_gpio.v : GPIO unit test (run by `make gpio`)
`include "defines.v"
module tb_gpio;
    logic clk = 0, rst = 1, req = 0, we = 0, rv, err, irq;
    logic [31:0] a = 0, wd = 0, rd;
    logic [7:0] pin = 0, o, oe;
    int errs = 0, n = 0;
    localparam DIR = 0, OUT = 4, IN = 8, IE = 12, IP = 16, TYPE = 20;
    always #5 clk = ~clk;
    gpio u (.clk_i(clk), .rst_i(rst), .req_i(req), .we_i(we), .be_i(4'hF), .addr_i(a), .wdata_i(wd),
            .rvalid_o(rv), .rdata_o(rd), .err_o(err), .gpio_i(pin), .gpio_o(o), .gpio_oe_o(oe), .irq_o(irq));
    task chk(string s, logic [31:0] g, logic [31:0] e);
        n++;
        if (g !== e) begin errs++; $display("[FAIL] %s: got %h, expect %h", s, g, e); end
    endtask
    task wr(logic [31:0] x, logic [31:0] d); req = 1; we = 1; a = 32'h1000_0000 + x; wd = d; @(negedge clk); req = 0; we = 0; endtask
    task rdc(string s, logic [31:0] x, logic [31:0] e); req = 1; we = 0; a = 32'h1000_0000 + x; #1 chk(s, rd, e); @(negedge clk); req = 0; endtask
    task tk(int k); repeat (k) @(negedge clk); endtask
    initial begin
        tk(3); rst = 0;
        for (int i = 0; i < 6; i++) rdc("reset value", 4 * i, 0);
        wr(DIR, 32'hFFFF_FF0F); rdc("DIR", DIR, 32'h0F); chk("oe", oe, 8'h0F);
        wr(OUT, 32'hA5); rdc("OUT", OUT, 32'hA5); chk("o", o, 8'hA5);
        wr(IN, 32'hFF); rdc("IN is read only", IN, 0);
        wr(TYPE, 32'hF0); rdc("TYPE", TYPE, 32'hF0);
        wr(IE, 32'h3C); rdc("IE", IE, 32'h3C); wr(IE, 0);
        req = 0; we = 1; a = 32'h1000_0000; wd = 0; tk(1); we = 0; rdc("we without req", DIR, 32'h0F);
        // edge, pin 4
        pin = 8'h10; tk(1); rdc("IN: 1 clk is too early", IN, 0); rdc("IN after 2 clk", IN, 32'h10); tk(1);
        rdc("edge -> IP", IP, 32'h10); chk("IE = 0: no irq", irq, 0);
        wr(IE, 32'h10); chk("irq", irq, 1);
        wr(IP, 32'hEF); rdc("write 0 keeps", IP, 32'h10);
        wr(IP, 32'h10); rdc("write 1 clears", IP, 0); chk("irq off", irq, 0);
        tk(4); rdc("still high: no new edge", IP, 0);
        pin = 0; tk(4); rdc("falling: nothing", IP, 0);
        // level, pin 1
        pin = 8'h02; tk(4); rdc("level -> IP", IP, 32'h02); chk("not enabled", irq, 0);
        wr(IE, 32'h02); chk("level irq", irq, 1);
        wr(IP, 32'h02); rdc("still high: set again", IP, 32'h02);
        pin = 0; tk(4); rdc("latched", IP, 32'h02); wr(IP, 32'h02); rdc("low: cleared", IP, 0);
        // event in the same clk as the clear must not be lost
        pin = 8'h20; tk(2); wr(IP, 32'h20); rdc("set wins over clear", IP, 32'h20);
        // independent pins
        wr(IP, 32'hFF); pin = 8'hE0; tk(4); rdc("two new edges", IP, 32'hC0); wr(IP, 32'h40); rdc("clear only one", IP, 32'h80);
        if (errs == 0) $display("[PASS] tb_gpio: %0d checks", n); else $display("[FAIL] tb_gpio: %0d of %0d", errs, n);
        $finish;
    end
endmodule
