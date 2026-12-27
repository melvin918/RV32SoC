`include "defines.v"

module branch_predict #(
    parameter int IdxBits = 6
)(
    
    input logic clk_i, 
    input logic rst_i, 

    // IF
    input logic [`ADDR_WIDTH-1:0] pc_i, 
    output logic pred_taken_o, 
    output logic [`ADDR_WIDTH-1:0] pred_target_o,


    input logic upd_en_i,
    input logic [`ADDR_WIDTH-1:0] upd_pc_i,
    input logic upd_taken_i, 
    input logic [`ADDR_WIDTH-1:0] upd_target_i
    
);

    localparam int Entries = 1 << IdxBits;
    localparam int TagBits = `ADDR_WIDTH - 2 - IdxBits ;

    logic btb_valid [0:Entries-1];
    logic [TagBits-1:0] btb_tag [0:Entries-1];
    logic [`ADDR_WIDTH-1:0] btb_target [0:Entries-1];

    // 2bits counter
    logic [1:0] bht [0:Entries-1];

    logic [IdxBits-1:0] rd_idx;
    logic [TagBits-1:0] rd_tag;
    assign rd_idx = pc_i[IdxBits+1:2];
    assign rd_tag = pc_i[`ADDR_WIDTH-1:IdxBits+2];

    logic [IdxBits-1:0] wr_idx;
    logic [TagBits-1:0] wr_tag;
    assign wr_idx = upd_pc_i[IdxBits+1:2];
    assign wr_tag = upd_pc_i[`ADDR_WIDTH-1:IdxBits+2];

    logic btb_hit;
    assign btb_hit = btb_valid[rd_idx] && (btb_tag[rd_idx] == rd_tag);
    assign pred_taken_o = btb_hit && bht[rd_idx][1];
    assign pred_target_o = btb_target[rd_idx];


    logic [1:0] cnt;
    logic [1:0] cnt_next;
    assign cnt = bht[wr_idx];

    always_comb begin
        cnt_next = cnt;
        if (upd_taken_i == 1'b1) begin
            if (cnt != 2'b11)
                cnt_next = cnt + 2'd1;
        end
        else begin
            if (cnt != 2'b00)
                cnt_next = cnt - 2'd1;
        end
    end

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            for (int i = 0; i < Entries; i++) begin
                btb_valid[i] <= 1'b0;
                btb_tag[i] <= '0;
                btb_target[i] <= '0;
                bht[i] <= 2'b01;
            end
        end
        else if (upd_en_i == 1'b1) begin
            bht[wr_idx] <= cnt_next;
            if (upd_taken_i == 1'b1) begin
                btb_valid[wr_idx] <= 1'b1;
                btb_tag[wr_idx] <= wr_tag;
                btb_target[wr_idx] <= upd_target_i;
            end
        end
    end

endmodule

