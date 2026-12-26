`include "defines.v"

module plic #(
    parameter int NrSources = 4
)(

    input logic clk_i,
    input logic rst_i,
    
    input logic we_i,
    input logic req_i,
    input logic [`DATA_WIDTH/8-1:0] be_i,
    input logic [`ADDR_WIDTH-1:0] addr_i,
    input logic [`DATA_WIDTH-1:0] wdata_i,

    output logic rvalid_o,
    output logic [`DATA_WIDTH-1:0] rdata_o,
    output logic err_o,

    input logic [NrSources:1] irq_src_i,
    output logic irq_external_o 
);

    localparam logic [25:0] PRIORITY_BASE ='0;
    localparam logic [25:0] PENDING_ADDR = 26'h000_1000;
    localparam logic [25:0] ENABLE_ADDR = 26'h000_2000;
    localparam logic [25:0] THRESHOLD_ADDR = 26'h020_0000;
    localparam logic [25:0] CLAIM_ADDR = 26'h020_0004;

    logic [25:0] offset;
    logic wr_en;
    logic rd_en;
    assign offset = {addr_i[25:2], 2'b00};
    assign wr_en = req_i && we_i;
    assign rd_en = req_i && !we_i;

    logic [2:0] prio [1:NrSources];
    logic [NrSources:1] enable;
    logic [2:0] threshold;
    logic [NrSources:1] pending;
    logic [NrSources:1] in_service;

    always_ff @(posedge clk_i) begin
        if (rst_i) begin
            for (int i = 1 ; i <= NrSources ; i++)
                prio[i] <= 3'd0;
            enable <= '0;
            threshold <= 3'd0;
        end
        else if (wr_en == 1'b1) begin
            for (int i = 1; i <= NrSources; i++) begin
                if (offset == (PRIORITY_BASE + 26'(4 * i)))
                    prio[i] <= wdata_i[2:0];
            end
            if (offset == ENABLE_ADDR)
                enable <= wdata_i[NrSources:1];
            if (offset == THRESHOLD_ADDR)
                threshold <= wdata_i[2:0];
        end
    end

    logic [2:0] best_prio;
    logic [31:0] best_id;
    always_comb begin
        best_prio = 3'd0;
        best_id = 32'd0;
        for (int i = 1 ; i <= NrSources ; i++) begin
            if (pending[i] && enable[i] && (prio[i] > best_prio)) begin
                best_prio = prio[i];
                best_id = 32'(i);
            end
        end
    end

    assign irq_external_o = (best_prio > threshold);

    logic claim;
    logic complete;
    assign claim = rd_en && (offset == CLAIM_ADDR);
    assign complete = wr_en && (offset == CLAIM_ADDR);

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            pending <= '0;
            in_service <= '0;
        end
        else begin
            for (int i = 1 ; i <= NrSources ; i++) begin
                if (claim && (best_id == 32'(i))) begin
                    pending[i] <= 1'b0;
                    in_service[i] <= 1'b1;
                end
                else if (complete && (wdata_i == 32'(i)))
                    in_service[i] <= 1'b0;
                else if (irq_src_i[i] && !in_service[i])
                    pending[i] <= 1'b1;
            end
        end
    end

    always_comb begin
        rdata_o = '0;
        for (int i = 1 ; i <= NrSources ; i++) begin
            if (offset == (PRIORITY_BASE + 26'(4 * i)))
                rdata_o = {29'b0, prio[i]};
        end
        case (offset)
            PENDING_ADDR:
                rdata_o[NrSources:1] = pending;
            ENABLE_ADDR:
                rdata_o[NrSources:1] = enable;
            THRESHOLD_ADDR:
                rdata_o[2:0] = threshold;
            CLAIM_ADDR:
                rdata_o = best_id;
            default: begin
            end
        endcase
    end

    assign rvalid_o = req_i;
    assign err_o = 1'b0;

endmodule


