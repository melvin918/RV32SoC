`include "defines.v"

module gpio #(
    parameter int NrPins = 8
)(  
    input logic clk_i,
    input logic rst_i,

    input logic req_i,
    input logic we_i,
    input logic [`DATA_WIDTH/8-1:0] be_i,
    input logic [`ADDR_WIDTH-1:0] addr_i,
    input logic [`DATA_WIDTH-1:0] wdata_i,

    output logic rvalid_o,
    output logic [`DATA_WIDTH-1:0] rdata_o,
    output logic err_o,

    input logic [NrPins-1:0] gpio_i,
    output logic [NrPins-1:0] gpio_o,
    output logic [NrPins-1:0] gpio_oe_o,

    output logic irq_o
);

    localparam logic [11:0] DIR_ADDR = 12'h000;
    localparam logic [11:0] OUT_ADDR = 12'h004;
    localparam logic [11:0] IN_ADDR = 12'h008;
    localparam logic [11:0] IE_ADDR = 12'h00C;
    localparam logic [11:0] IP_ADDR = 12'h010;
    localparam logic [11:0] TYPE_ADDR = 12'h014;

    logic [11:0] offset;
    logic wr_en;
    assign offset = {addr_i[11:2], 2'b00};
    assign wr_en = req_i && we_i;

    logic [NrPins-1:0] dir;   // 1 = output, 0 = input
    logic [NrPins-1:0] out;
    logic [NrPins-1:0] ie;   // 1 = pin may interrupt
    logic [NrPins-1:0] ip;   // 1 = event happened, write 1 to clear
    logic [NrPins-1:0] itype;   // 1 = rising edge, 0 = high level

    logic [NrPins-1:0] sync1;
    logic [NrPins-1:0] sync2;
    logic [NrPins-1:0] prev;

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            sync1 <= '0;
            sync2 <= '0;
            prev <= '0;
        end
        else begin
            sync1 <= gpio_i;
            sync2 <= sync1;
            prev <= sync2;
        end
    end

    logic [NrPins-1:0] rising;
    logic [NrPins-1:0] event_set;
    assign rising = sync2 & ~prev;
    assign event_set = (itype & rising) | (~itype & sync2);

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            dir <= '0;
            out <= '0;
            ie <= '0;
            itype <= '0;
        end
        else if (wr_en == 1'b1) begin
            case (offset)
                DIR_ADDR:
                    dir <= wdata_i[NrPins-1:0];
                OUT_ADDR:
                    out <= wdata_i[NrPins-1:0];
                IE_ADDR:
                    ie <= wdata_i[NrPins-1:0];
                TYPE_ADDR:
                    itype <= wdata_i[NrPins-1:0];
                default: begin
                end
            endcase
        end
    end

    logic [NrPins-1:0] ip_clear;
    assign ip_clear = ((wr_en == 1'b1) && (offset == IP_ADDR)) ? wdata_i[NrPins-1:0] : '0;

    always_ff @(posedge clk_i) begin
        if(rst_i)
            ip <= '0;
        else
            ip <= (ip & ~ip_clear) | event_set;
    end 

    always_comb begin 
        rdata_o = '0;
        case (offset)
            DIR_ADDR:
                rdata_o[NrPins-1:0] = dir;
            OUT_ADDR:
                rdata_o[NrPins-1:0] = out;
            IN_ADDR:
                rdata_o[NrPins-1:0] = sync2;
            IE_ADDR:
                rdata_o[NrPins-1:0] = ie;
            IP_ADDR:
                rdata_o[NrPins-1:0] = ip;
            TYPE_ADDR:
                rdata_o[NrPins-1:0] = itype;
            default: begin
            end
        endcase
    end

    assign gpio_o = out;
    assign gpio_oe_o = dir;
    assign irq_o = |(ip & ie);

    assign rvalid_o = req_i;
    assign err_o = 1'b0;

endmodule
