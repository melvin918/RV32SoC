`include "defines.v"

// simulation model of a slow main memory (one for instructions, one for data):
// the data comes from dpram, this module only decides when an access is done.
//   first word of a block : Latency extra clk, next words of the same block : 1 clk each
//   BurstBytes = 4  -> every word waits (no cache), 16 -> a cache line is one burst
//   Restart = 1     -> the same address again is a new access (load / store without cache);
//                      0 for IF, which may hold a finished fetch while ID is stalled
module mem_delay #(
    parameter int Latency = 0,
    parameter int BurstBytes = 4,
    parameter int Restart = 0
)(
    input logic clk_i,
    input logic rst_i,

    input logic req_i,
    input logic [`ADDR_WIDTH-1:0] addr_i,
    output logic rvalid_o
);

    localparam int BlockLsb = $clog2(BurstBytes);
    localparam logic [15:0] Wait = 16'(Latency);

    logic last_req;
    logic last_rvalid;
    logic [`ADDR_WIDTH-1:BlockLsb] last_block;
    logic [15:0] cnt;                            // clk already waited for last_block
    logic [15:0] waited;                         // the same for the address now

    logic same;                                  // still the access (or burst) of the last clk
    assign same = (last_req == 1'b1) && (addr_i[`ADDR_WIDTH-1:BlockLsb] == last_block)
                  && !((Restart != 0) && (last_rvalid == 1'b1));
    assign waited = same ? cnt : '0;
    assign rvalid_o = req_i && (waited == Wait);

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            last_req <= 1'b0;
            last_rvalid <= 1'b0;
            last_block <= '0;
            cnt <= '0;
        end
        else begin
            last_req <= req_i;
            last_rvalid <= rvalid_o;
            last_block <= addr_i[`ADDR_WIDTH-1:BlockLsb];
            cnt <= (waited == Wait) ? Wait : waited + 1'b1;
        end
    end

endmodule
