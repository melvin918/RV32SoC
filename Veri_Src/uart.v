`include "defines.v"

module uart (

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


    input logic rx_i,
    output logic tx_o,

    output logic irq_o
);


    localparam logic [11:0] DATA_ADDR = 12'h000;
    localparam logic [11:0] STATUS_ADDR = 12'h004;
    localparam logic [11:0] IE_ADDR = 12'h008;
    localparam logic [11:0] DIV_ADDR = 12'h00C;

    logic [11:0] offset;
    logic wr_en;
    logic rd_en;
    assign offset = {addr_i[11:2], 2'b00};
    assign wr_en = req_i && we_i;
    assign rd_en = req_i && !we_i;

    logic data_wr;
    logic data_rd;
    logic status_wr;
    assign data_wr = wr_en && (offset == DATA_ADDR);
    assign data_rd = rd_en && (offset == DATA_ADDR);
    assign status_wr = wr_en && (offset == STATUS_ADDR);

    logic tx_ie;
    logic rx_ie;
    logic [15:0] div;

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            tx_ie <= 1'b0;
            rx_ie <= 1'b0;
            div <= 16'd867;
        end
        else if  (wr_en == 1'b1) begin
            case (offset)
                IE_ADDR: begin
                    tx_ie <= wdata_i[0];
                    rx_ie <= wdata_i[1];
                end
                DIV_ADDR:
                    div <= wdata_i[15:0];
                default: begin
                end
            endcase
        end
    end

    logic [7:0] tx_buf;
    logic tx_full;
    logic tx_busy;
    logic [9:0] tx_shift;
    logic [3:0] tx_bit;
    logic [15:0] tx_cnt;

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            tx_buf <= '0;
            tx_full <= 1'b0;
            tx_busy <= 1'b0;
            tx_shift <= '1;
            tx_bit <= '0;
            tx_cnt <= '0;
        end
        else begin
            if ((data_wr == 1'b1) && (tx_full == 1'b0)) begin
                tx_buf <= wdata_i[7:0];
                tx_full <= 1'b1;
            end
            
            if (tx_busy == 1'b0) begin
                if (tx_full == 1'b1) begin
                    tx_shift <= {1'b1, tx_buf, 1'b0};
                    tx_full <= 1'b0;
                    tx_busy <= 1'b1;
                    tx_bit <= '0;
                    tx_cnt <= '0;
                end
            end
            else if (tx_cnt >= div) begin
                tx_cnt <= '0;
                tx_shift <= {1'b1, tx_shift[9:1]};
                if (tx_bit == 4'd9)
                    tx_busy <= 1'b0;
                else
                    tx_bit <= tx_bit + 4'd1;
            end
            else
                tx_cnt <= tx_cnt + 16'd1;
        end
    end

    logic rx_sync1;
    logic rx_sync2;
    logic rx_prev;
    logic rx_fall;

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            rx_sync1 <= 1'b1;
            rx_sync2 <= 1'b1;
            rx_prev <= 1'b1; 
        end
        else begin
            rx_sync1 <= rx_i;
            rx_sync2 <= rx_sync1;
            rx_prev <= rx_sync2;
        end
    end

    assign rx_fall = rx_prev && !rx_sync2;

    logic rx_busy;
    logic [3:0] rx_bit; 
    logic [15:0] rx_cnt;
    logic [7:0] rx_shift;

    logic rx_sample;
    assign rx_sample = rx_busy && (rx_cnt >= ((rx_bit == 4'd0) ? {1'b0, div[15:1]} : div));
    
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            rx_busy <= 1'b0;
            rx_bit <= '0;
            rx_cnt <= '0;
            rx_shift <= '0;
        end
        else if (rx_busy == 1'b0) begin
            rx_bit <= '0;
            rx_cnt <= '0;
            rx_busy <= rx_fall;
        end
        else if (rx_sample == 1'b1) begin
            rx_cnt <= '0;
            rx_bit <= rx_bit + 4'd1;
            if (rx_bit == 4'd0)
                rx_busy <= !rx_sync2; 
            else if (rx_bit == 4'd9)
                rx_busy <= 1'b0;
            else
                rx_shift <= {rx_sync2, rx_shift[7:1]};
        end
        else
            rx_cnt <= rx_cnt + 16'd1;
    end

    logic rx_done; 
    logic [7:0] rx_data;
    logic rx_valid; 
    logic overrun; 
    logic frame_err; 
    assign rx_done = rx_sample && (rx_bit == 4'd9);
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            rx_data <= '0;
            rx_valid <= 1'b0;
            overrun <= 1'b0;
            frame_err <= 1'b0;
        end
        else begin

            if (data_rd == 1'b1)
                rx_valid <= 1'b0;
            if ((status_wr == 1'b1) && (wdata_i[3] == 1'b1))
                overrun <= 1'b0;
            if ((status_wr == 1'b1) && (wdata_i[4] == 1'b1))
                frame_err <= 1'b0;

            if (rx_done == 1'b1) begin
                if (rx_sync2 == 1'b0)
                    frame_err <= 1'b1;
                else if ((rx_valid == 1'b1) && (data_rd == 1'b0))
                    overrun <= 1'b1;
                else begin
                    rx_data <= rx_shift;
                    rx_valid <= 1'b1;
                end
            end
        end
    end

    always_comb begin
        rdata_o = '0;
        case (offset)
            DATA_ADDR:
                rdata_o[7:0] = rx_data;
            STATUS_ADDR:
                rdata_o[4:0] = {frame_err, overrun, tx_busy || tx_full, rx_valid, !tx_full};
            IE_ADDR:
                rdata_o[1:0] = {rx_ie, tx_ie};
            DIV_ADDR:
                rdata_o[15:0] = div;
            default: begin
            end
        endcase
    end

    assign tx_o = tx_shift[0];
    assign irq_o = (tx_ie && !tx_full) || (rx_ie && rx_valid);

    assign rvalid_o = req_i;
    assign err_o = 1'b0;

endmodule
