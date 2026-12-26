// tb_plic.v : PLIC unit test (run by `make plic`)
`include "defines.v"

module tb_plic;
 logic clk=0,rst=1,req=0,we=0,rv,err,irq; logic [31:0] a=0,wd=0,rd; logic [4:1] src=0; int errs=0,n=0;
 always #5 clk=~clk;
 plic u(.clk_i(clk),.rst_i(rst),.req_i(req),.we_i(we),.be_i(4'hf),.addr_i(a),.wdata_i(wd),.rvalid_o(rv),.rdata_o(rd),.err_o(err),.irq_src_i(src),.irq_external_o(irq));
 task chk(string s,logic [31:0] g,e); n++; if(g!==e) begin errs++; $display("[FAIL] %s got %h exp %h",s,g,e); end endtask
 task wr(logic [31:0] x,d); req=1;we=1;a=32'h0c000000+x;wd=d;@(negedge clk);req=0;we=0; endtask
 task rdc(string s,logic [31:0] x,e); req=1;we=0;a=32'h0c000000+x;#1 chk(s,rd,e);@(negedge clk);req=0; endtask
 task tk(int k); repeat(k) @(negedge clk); endtask
 localparam P=0,PEND=32'h1000,EN=32'h2000,TH=32'h200000,CL=32'h200004;
 initial begin tk(3); rst=0;
  for(int i=1;i<=4;i++) begin wr(4*i,i+1); rdc("prio",4*i,i+1); end
  rdc("prio0",0,0); wr(EN,32'hffffffff); rdc("en",EN,32'h1e); wr(TH,5); rdc("th",TH,5); wr(TH,0);
  chk("idle",irq,0); rdc("claim none",CL,0);
  src=4'b0101; tk(1); chk("irq",irq,1); rdc("pend",PEND,32'h0a);
  a=32'h0c200004; tk(2); rdc("claim w/o req has no effect",PEND,32'h0a);
  rdc("claim hi prio",CL,3); rdc("pend2",PEND,32'h02); rdc("claim next",CL,1); chk("none left",irq,0);
  tk(3); rdc("in service not re-pended",PEND,0);
  wr(CL,3); tk(1); rdc("still high -> again",PEND,32'h08); src=4'b0001; rdc("claim",CL,3); wr(CL,3); tk(2); rdc("low -> no",PEND,0);
  src=0; wr(CL,1); tk(2); chk("quiet",irq,0);
  for(int i=1;i<=4;i++) wr(4*i,2); src=4'b1110; tk(1); rdc("tie -> small id",CL,2); wr(TH,2); chk("threshold",irq,0); wr(TH,1); chk("threshold2",irq,1);
  wr(EN,32'h10); rdc("enable mask",CL,4); chk("masked",irq,0); wr(EN,32'h1e); chk("unmask",irq,1); wr(CL,9); wr(32'hc,0); chk("prio0 never",irq,0); wr(32'hc,1); chk("prio=th",irq,0);
  src=4'b0; tk(1); rdc("pending latched",PEND,32'h08);
  if(errs==0) $display("[PASS] %0d",n); else $display("[FAIL] %0d",errs); $finish; end
endmodule
