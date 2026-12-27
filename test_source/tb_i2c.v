// tb_i2c.v : I2C master unit test (run by `make i2c`)
//   the other side is an independent slave model: 256-byte memory at address 0x50,
//   first written byte = memory address, optional clock stretching
`include "defines.v"
module tb_i2c;
    logic clk = 0, rst = 1, req = 0, we = 0, rv, err, irq;
    logic [31:0] a = 0, wd = 0, rd;
    int errs = 0, n = 0;
    localparam DATA = 0, CMD = 4, ST = 8, IE = 12, DIV = 16;
    localparam C_START = 1, C_STOP = 2, C_WR = 4, C_RD = 8, C_NACK = 16;
    always #5 clk = ~clk;

    // wired-AND bus
    logic scl_oe, sda_oe, s_scl_oe = 0, s_sda_oe = 0;
    wire scl = !(scl_oe || s_scl_oe);
    wire sda = !(sda_oe || s_sda_oe);
    i2c u (.clk_i(clk), .rst_i(rst), .req_i(req), .we_i(we), .be_i(4'hF), .addr_i(a), .wdata_i(wd),
           .rvalid_o(rv), .rdata_o(rd), .err_o(err), .scl_i(scl), .scl_oe_o(scl_oe),
           .sda_i(sda), .sda_oe_o(sda_oe), .irq_o(irq));

    task chk(string s, logic [31:0] g, logic [31:0] e);
        n++;
        if (g !== e) begin errs++; if (errs < 20) $display("[FAIL] %s: got %h, expect %h (t=%0t)", s, g, e, $time); end
    endtask
    task wr(logic [31:0] x, logic [31:0] d); req = 1; we = 1; a = 32'h1000_3000 + x; wd = d; @(negedge clk); req = 0; we = 0; endtask
    task look(string s, logic [31:0] x, logic [31:0] e); req = 1; a = 32'h1000_3000 + x; #1 chk(s, rd, e); @(negedge clk); req = 0; endtask
    task automatic finish_cmd();
        int t = 0;
        a = 32'h1000_3000 + ST; #1;
        while (rd[0] && t < 200000) begin @(negedge clk); #1; t++; end
        chk("command ends", t < 200000, 1); @(negedge clk);
    endtask
    task cmd(int c); wr(CMD, c); finish_cmd(); endtask
    task put(logic [7:0] b, int c); wr(DATA, b); cmd(c | C_WR); endtask

    // ---- slave ----
    logic [7:0] mem [0:255];
    logic [7:0] sh, ptr;
    int bitn = 0, starts = 0, stops = 0, stretch = 0, acks_seen = 0, nacks_seen = 0;
    logic active = 0, reading = 0, first = 0, selected = 0, is_addr = 0;
    always @(negedge sda) if (scl && !rst) begin
        starts++; active = 1; is_addr = 1; bitn = 0; selected = 0; reading = 0;
    end
    always @(posedge sda) if (scl && !rst) begin stops++; active = 0; selected = 0; end
    always @(posedge scl) if (active) begin
        if (bitn < 8) sh = {sh[6:0], sda};
        else if (reading && !is_addr) begin
            if (sda) begin nacks_seen++; selected = 0; end else acks_seen++;
        end
        bitn++;
    end
    always @(negedge scl) if (active) begin
        #12;                                         // slave output delay
        if (bitn == 8) begin                         // ack slot
            if (is_addr) begin
                selected = (sh[7:1] == 7'h50); reading = sh[0] && selected;
                first = !sh[0]; s_sda_oe = selected;
            end
            else if (!reading) begin
                s_sda_oe = selected;
                if (selected) begin
                    if (first) begin ptr = sh; first = 0; end
                    else begin mem[ptr] = sh; ptr++; end
                end
            end
            else s_sda_oe = 0;
        end
        else begin
            if (bitn == 9) begin
                bitn = 0; is_addr = 0;
                if (reading && selected) begin sh = mem[ptr]; ptr++; end
            end
            s_sda_oe = 0;
            if (reading && !is_addr && selected) s_sda_oe = !out_bit();
        end
        if (stretch > 0) begin s_scl_oe = 1; repeat (stretch) @(negedge clk); s_scl_oe = 0; end
    end
    logic [7:0] obyte;
    function logic out_bit();
        if (bitn == 0) obyte = sh;
        return obyte[7 - bitn];
    endfunction

    // ---- timing monitor ----
    int div = 7, hi = 0, lo = 0, minhi = 1 << 30, minlo = 1 << 30; logic ps = 1;
    int hold = 0, minsetup = 1 << 30, sda_age = 0; logic pd = 1;
    always @(negedge clk) begin
        if (sda !== pd) sda_age = 0; else sda_age++;
        if (scl && !ps) begin if (active && lo < minlo) minlo = lo; if (active && sda_age < minsetup) minsetup = sda_age; hi = 0; end
        if (!scl && ps) begin if (active && hi < minhi) minhi = hi; lo = 0; end
        if (scl) hi++; else lo++;
        ps = scl; pd = sda;
    end

    logic [7:0] shadow [0:255];
    logic [7:0] adr, b;
    int s0, p0, len, dv, t0;
    initial begin
        for (int i = 0; i < 256; i++) begin mem[i] = 8'(i * 7 + 3); shadow[i] = 8'(i * 7 + 3); end
        repeat (4) @(negedge clk); rst = 0; @(negedge clk);
        look("DIV reset", DIV, 249); look("ST reset", ST, 0); look("IE reset", IE, 0);
        chk("idle lines", {scl, sda}, 3);
        wr(DIV, 7); look("DIV", DIV, 7); look("CMD reads 0", CMD, 0);
        wr(CMD, 0); look("empty command ignored", ST, 0);
        wr(CMD, 16); look("nack alone ignored", ST, 0);

        // write 0xA5 to mem[0x12], by hand
        wr(IE, 1); chk("irq low", irq, 0);
        wr(DATA, 8'hA0); wr(CMD, C_START | C_WR); look("busy", ST, 1);
        wr(DATA, 8'hFF); wr(CMD, C_STOP);            // both must not disturb the running byte
        finish_cmd(); look("acked, done", ST, 4); chk("irq", irq, 1);
        chk("scl held low between bytes", scl, 0); chk("no stop", stops, 0); chk("one start", starts, 1);
        repeat (100) @(negedge clk); chk("still held", scl, 0);
        wr(ST, 1); look("write 0 to bit 2 keeps it", ST, 4);
        wr(ST, 4); look("done cleared", ST, 0); chk("irq gone", irq, 0);
        wr(IE, 0); put(8'h12, 0); chk("no irq when IE = 0", irq, 0); look("done", ST, 4);
        put(8'hA5, C_STOP); look("ack", ST, 4);
        chk("mem written", mem[8'h12], 8'hA5); shadow[8'h12] = 8'hA5;
        chk("one stop", stops, 1); chk("idle lines", {scl, sda}, 3);

        // read it back, repeated start
        put(8'hA0, C_START); put(8'h12, 0); put(8'hA1, C_START); look("ack", ST, 4);
        chk("repeated start, no stop", {starts[7:0], stops[7:0]}, {8'd3, 8'd1});
        cmd(C_RD); look("data 0", DATA, 8'hA5); chk("master acked", acks_seen, 1);
        cmd(C_RD | C_NACK | C_STOP); look("data 1", DATA, shadow[8'h13]); chk("master nacked", nacks_seen, 1);
        chk("stop", stops, 2); chk("idle lines", {scl, sda}, 3);

        // nobody at 0x51
        put(8'hA2, C_START); look("nack", ST, 6); cmd(C_STOP); look("nack stays", ST, 6);
        chk("stop only", stops, 3); chk("idle lines", {scl, sda}, 3);
        put(8'hA0, C_START | C_STOP); look("ack clears nack", ST, 4); chk("probe stop", stops, 4);

        // start alone, then start + stop
        s0 = starts; cmd(C_START); chk("start alone", {scl, sda}, 0);
        cmd(C_START); chk("start again releases sda first", starts - s0, 2); cmd(C_START | C_STOP); chk("lines", {scl, sda}, 3);

        // length of one byte: 36 phases, only the synchronizer may add a little
        s0 = 0; wr(DATA, 8'hA0); wr(CMD, C_START | C_WR); t0 = $time; finish_cmd();
        s0 = ($time - t0) / 10; chk("byte time", s0 >= 40 * 8 && s0 <= 40 * 8 + 10 * 4 + 4, 1);
        cmd(C_STOP);

        // random transfers, random speed, with and without stretching
        for (int k = 0; k < 150; k++) begin
            dv = $urandom_range(4, 20); wr(DIV, dv);
            stretch = (k % 3 == 2) ? $urandom_range(1, 200) : 0;
            minhi = 1 << 30; minlo = 1 << 30; minsetup = 1 << 30;
            adr = 8'($urandom); len = $urandom_range(1, 6); s0 = starts; p0 = stops;
            put(8'hA0, C_START); look("w addr ack", ST, 4); put(adr, 0);
            if (k[0]) begin
                for (int i = 0; i < len; i++) begin
                    b = 8'($urandom); shadow[8'(adr + i)] = b;
                    put(b, (i == len - 1) ? C_STOP : 0); look("w ack", ST, 4);
                    chk("mem", mem[8'(adr + i)], b);
                end
                chk("starts", starts - s0, 1);
            end
            else begin
                put(8'hA1, C_START); look("r addr ack", ST, 4);
                for (int i = 0; i < len; i++) begin
                    cmd((i == len - 1) ? (C_RD | C_NACK | C_STOP) : C_RD);
                    look("r data", DATA, shadow[8'(adr + i)]);
                end
                chk("starts", starts - s0, 2);
            end
            chk("stops", stops - p0, 1); chk("idle lines", {scl, sda}, 3);
            chk("scl high >= 2 phases", minhi >= 2 * (dv + 1), 1);
            chk("scl low >= 2 phases", minlo >= 2 * (dv + 1), 1);
            chk("sda setup", minsetup >= dv - 2, 1);
        end
        for (int i = 0; i < 256; i++) chk("final mem", mem[i], shadow[i]);

        // reset in the middle of a byte releases the lines
        stretch = 0; wr(DATA, 8'h00); wr(CMD, C_START | C_WR); repeat (150) @(negedge clk);
        rst = 1; @(negedge clk); rst = 0; chk("reset releases", {scl_oe, sda_oe}, 0); look("idle", ST, 0);
        if (errs == 0) $display("[PASS] tb_i2c: %0d checks", n); else $display("[FAIL] %0d errors", errs);
        $finish;
    end
endmodule
