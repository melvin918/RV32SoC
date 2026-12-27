`include "defines.v"

module timer (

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

    output logic irq_o
);


    localparam logic [11:0] CTRL_ADDR = 12'h000;
    localparam logic [11:0] PRESCALE_ADDR = 12'h004;
    localparam logic [11:0] PERIOD_ADDR = 12'h008;
    localparam logic [11:0] COUNT_ADDR = 12'h00C;
    localparam logic [11:0] IP_ADDR = 12'h010;

    logic [11:0] offset;
    logic wr_en;
    assign offset = {addr_i[11:2], 2'b00};
    assign wr_en = req_i && we_i;

    logic en;
    logic ie;
    logic oneshot;
    logic [15:0] prescale;
    logic [`DATA_WIDTH-1:0] period;
    logic [`DATA_WIDTH-1:0] count;
    logic ip;  

    logic [15:0] pre_cnt;
    logic tick;
    assign tick = (en == 1'b1) && (pre_cnt >= prescale);
    
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1)
            pre_cnt <= '0;
        else if ((en == 1'b0) || (tick == 1'b1))
            pre_cnt <= '0;
        else
            pre_cnt <= pre_cnt + 16'd1;
    end

    logic event_set;
    assign event_set = (tick == 1'b1) && (count >= period);

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) 
            count <= '0;
        else if ((wr_en == 1'b1) && (offset == COUNT_ADDR))
            count <= wdata_i;
        else if (event_set == 1'b1)
            count <= '0;
        else if (tick == 1'b1)
            count <= count + 32'd1;            
    end

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            en <= '0;
            ie <= '0;
            oneshot <= '0;
            prescale <= '0;
            period <= '1;
        end
        else begin
            if ((event_set == 1'b1) && (oneshot == 1'b1))
                en <= 1'b0;
            
            if (wr_en == 1'b1) begin
                case (offset)
                    CTRL_ADDR: begin
                        en <= wdata_i[0];
                        ie <= wdata_i[1];
                        oneshot <= wdata_i[2];
                    end
                    PRESCALE_ADDR:
                        prescale <= wdata_i[15:0];
                    PERIOD_ADDR:
                        period <= wdata_i;
                    
                    default: begin
                    end
                endcase
            end
        end
    end

    logic ip_clear;
    assign ip_clear = (wr_en == 1'b1) && (offset == IP_ADDR) && (wdata_i[0] == 1'b1);

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1)
            ip <= 1'b0;
        else if (event_set == 1'b1)
            ip <= 1'b1;
        else if (ip_clear == 1'b1)
            ip <= 1'b0;
    end

    always_comb begin
        rdata_o = '0;
        case (offset)
            CTRL_ADDR:
                rdata_o[2:0] = {oneshot, ie, en};
            PRESCALE_ADDR:
                rdata_o[15:0] = prescale;
            PERIOD_ADDR:
                rdata_o = period;
            COUNT_ADDR:
                rdata_o = count;
            IP_ADDR:
                rdata_o[0] = ip;
            default: begin
            end
        endcase
    end

    assign irq_o = ip & ie;
    assign rvalid_o = req_i;
    assign err_o = 1'b0;

endmodule
