// tb_uart.v : UART unit test (run by `make uart`)
//   the serial side is an independent model (send_frame / monitor), not a loopback
`include "defines.v"
module tb_uart;
    logic clk = 0, rst = 1, req = 0, we = 0, rv, err, irq, tx;
    logic rx = 1;
    logic [31:0] a = 0, wd = 0, rd;
    int errs = 0, n = 0, bitclk = 16;
    localparam DATA = 0, ST = 4, IE = 8, DIV = 12;
    always #5 clk = ~clk;
    uart u (.clk_i(clk), .rst_i(rst), .req_i(req), .we_i(we), .be_i(4'hF), .addr_i(a), .wdata_i(wd),
            .rvalid_o(rv), .rdata_o(rd), .err_o(err), .rx_i(rx), .tx_o(tx), .irq_o(irq));
    task chk(string s, logic [31:0] g, logic [31:0] e);
        n++;
        if (g !== e) begin errs++; if (errs < 20) $display("[FAIL] %s: got %h, expect %h", s, g, e); end
    endtask
    task wr(logic [31:0] x, logic [31:0] d); req = 1; we = 1; a = 32'h1000_2000 + x; wd = d; @(negedge clk); req = 0; we = 0; endtask
    task look(string s, logic [31:0] x, logic [31:0] e); a = 32'h1000_2000 + x; #1 chk(s, rd, e); endtask  // no req: no side effect
    task take(string s, logic [31:0] e); req = 1; we = 0; a = 32'h1000_2000; #1 chk(s, rd, e); @(negedge clk); req = 0; endtask
    task tk(int c); repeat (c) @(negedge clk); endtask
    // sender: t = time of one bit in ps-like units (10 = one clk)
    task send_frame(logic [7:0] b, int t, logic stop);
        rx = 0; #(t); for (int i = 0; i < 8; i++) begin rx = b[i]; #(t); end rx = stop; #(t); rx = 1;
    endtask
    // monitor: every bit must be exactly bitclk long, checked at first and last clk
    logic [7:0] got [0:63]; int gn = 0; logic bad = 0;
    initial forever begin
        logic [9:0] f; int bc;
        @(negedge clk);
        if (!rst && tx === 1'b0) begin
            bc = bitclk;
            for (int i = 0; i < 10; i++) begin
                f[i] = tx;
                for (int k = 1; k < bc; k++) begin @(negedge clk); if (tx !== f[i]) bad = 1; end
                if (i < 9) @(negedge clk);
            end
            if (f[9] !== 1'b1 || f[0] !== 1'b0) bad = 1;
            got[gn] = f[8:1]; gn++;
        end
    end
    logic [7:0] b; int t, w; int kept = 0, lost = 0;
    initial begin
        tk(3); rst = 0;
        look("reset DATA", DATA, 0); look("reset STATUS", ST, 1); look("reset IE", IE, 0); look("reset DIV", DIV, 867); chk("tx idle", tx, 1);
        wr(DIV, 32'hFFFF_000F); look("DIV", DIV, 15); wr(IE, 32'hFF); look("IE", IE, 3); wr(IE, 0);
        // transmit
        wr(DATA, 8'hA5); look("buffer full", ST, 4); tk(1); look("moved to shift: ready again", ST, 5);
        wr(DATA, 8'h3C); look("second waits", ST, 4); wr(DATA, 8'hFF); look("third ignored", ST, 4);
        wr(IE, 1); chk("full: no tx irq", irq, 0); tk(161); chk("ready: tx irq", irq, 1); wr(IE, 0); chk("ie off", irq, 0);
        look("still sending", ST, 5); tk(170); look("all sent", ST, 1); chk("2 frames", gn, 2); chk("byte 0", got[0], 8'hA5); chk("byte 1", got[1], 8'h3C); chk("bit timing", bad, 0);
        // receive
        wr(IE, 2); send_frame(8'h5A, 160, 1); tk(4); look("rx valid", ST, 3); chk("rx irq", irq, 1);
        look("look", DATA, 8'h5A); look("without req: still valid", ST, 3);
        wr(DATA, 8'h00); look("a write does not take it", ST, 32'h6); take("read", 8'h5A); chk("irq off", irq, 0); tk(200); look("empty", ST, 1);
        // overrun: old byte stays
        send_frame(8'h11, 160, 1); send_frame(8'h22, 160, 1); tk(4); look("overrun", ST, 32'hB); take("old byte", 8'h11); look("sticky", ST, 32'h9);
        wr(ST, 32'h17); look("write 0 keeps", ST, 9); wr(ST, 8); look("cleared", ST, 1);
        // frame error, line stuck low
        send_frame(8'h77, 160, 0); tk(10); look("frame error, no byte", ST, 32'h11); wr(ST, 32'h10); look("cleared", ST, 1);
        rx = 0; tk(1000); look("break: one error only", ST, 32'h11); wr(ST, 32'h10); tk(400); look("break: no new error", ST, 1); rx = 1; tk(20); look("back to idle", ST, 1);
        // glitch shorter than half a bit
        rx = 0; tk(5); rx = 1; tk(300); look("glitch ignored", ST, 1);
        send_frame(8'h81, 160, 1); tk(4); take("works after glitch", 8'h81);
        // read in the very clk in which the next byte arrives
        // the 2nd byte must be received, or reported as overrun: never lost in silence
        for (int c = 0; c < 40; c++) begin
            send_frame(8'hC0, 160, 1); tk(4);
            fork send_frame(8'hC1, 160, 1); begin tk(135 + c); take("race: old byte", 8'hC0); end join
            tk(20); a = ST; #1;
            if (rd[1]) begin kept++; chk("race: no overrun", 32'(rd[3]), 0); take("race: new byte", 8'hC1); end
            else begin lost++; chk("race: overrun reported", 32'(rd[3]), 1); end
            wr(ST, 8);
        end
        chk("race: both cases seen", 32'(kept > 0 && lost > 0), 1);
        wr(ST, 32'h18); wr(IE, 0);
        // random: phase, speed error up to 3 %, no gap between frames
        a = DATA; req = 1; tk(1); req = 0;
        for (int k = 0; k < 1000; k++) begin
            b = 8'($urandom); t = $urandom_range(165, 155); w = $urandom_range(9); #(w);
            send_frame(b, t, 1); @(negedge clk); tk(3);
            look("random status", ST, 3); take("random byte", 32'(b));
        end
        // several speeds, both directions at the same time
        for (int d = 3; d < 40; d += 5) begin
            tk(500); wr(DIV, d); bitclk = d + 1; gn = 0; b = 8'($urandom);
            fork send_frame(b, 10 * (d + 1), 1); wr(DATA, 32'(~b)); join
            tk(d + 10); take("speed rx", 32'(b)); chk("speed tx count", gn, 1); chk("speed tx", 32'(got[0]), 32'(8'(~b)));
        end
        chk("bit timing", bad, 0); look("no error left", ST, 1);
        if (errs == 0) $display("[PASS] tb_uart: %0d checks", n); else $display("[FAIL] tb_uart: %0d of %0d", errs, n);
        $finish;
    end
endmodule
