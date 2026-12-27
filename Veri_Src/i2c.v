`include "defines.v"

module i2c (
    input logic clk_i,
    input logic rst_i,

    // bus device port
    input logic req_i,
    input logic we_i,
    input logic [`DATA_WIDTH/8-1:0] be_i,
    input logic [`ADDR_WIDTH-1:0] addr_i,
    input logic [`DATA_WIDTH-1:0] wdata_i,

    output logic rvalid_o,
    output logic [`DATA_WIDTH-1:0] rdata_o,
    output logic err_o,

    // i2c lines, open drain : oe = 1 pulls the line to 0, oe = 0 lets it go to 1
    input logic scl_i,
    output logic scl_oe_o,
    input logic sda_i,
    output logic sda_oe_o,

    // to plic
    output logic irq_o
);

    localparam logic [11:0] DATA_ADDR   = 12'h000;
    localparam logic [11:0] CMD_ADDR    = 12'h004;
    localparam logic [11:0] STATUS_ADDR = 12'h008;
    localparam logic [11:0] IE_ADDR     = 12'h00C;
    localparam logic [11:0] DIV_ADDR    = 12'h010;

    localparam logic [1:0] IDLE  = 2'd0;
    localparam logic [1:0] START = 2'd1;
    localparam logic [1:0] BYTE  = 2'd2;
    localparam logic [1:0] STOP  = 2'd3;

    logic [11:0] offset;
    logic wr_en;
    assign offset = {addr_i[11:2], 2'b00};
    assign wr_en = req_i && we_i;

    logic [1:0] state;
    logic busy;
    logic cmd_wr;
    logic done_clear;
    assign busy = (state != IDLE);
    assign cmd_wr = wr_en && (offset == CMD_ADDR) && !busy && (wdata_i[3:0] != 4'd0);
    assign done_clear = wr_en && (offset == STATUS_ADDR) && wdata_i[2];

    logic [7:0] tx_data;
    logic ie;
    logic [15:0] div;
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            tx_data <= '0;
            ie <= 1'b0;
            div <= 16'd249;
        end
        else if (wr_en == 1'b1) begin
            case (offset)
                DATA_ADDR:
                    tx_data <= wdata_i[7:0];
                IE_ADDR:
                    ie <= wdata_i[0];
                DIV_ADDR:
                    div <= wdata_i[15:0];
                default: begin
                end
            endcase
        end
    end

    logic scl_sync1;
    logic scl_sync2;
    logic sda_sync1;
    logic sda_sync2;
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            scl_sync1 <= 1'b1;
            scl_sync2 <= 1'b1;
            sda_sync1 <= 1'b1;
            sda_sync2 <= 1'b1;
        end
        else begin
            scl_sync1 <= scl_i;
            scl_sync2 <= scl_sync1;
            sda_sync1 <= sda_i;
            sda_sync2 <= sda_sync1;
        end
    end

    logic [1:0] phase;
    logic [15:0] cnt;
    logic stretch;
    logic tick;
    assign stretch = (phase == 2'd1) && !scl_sync2;
    assign tick = busy && !stretch && (cnt >= div);
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            phase <= '0;
            cnt <= '0;
        end
        else if (busy == 1'b0) begin
            phase <= '0;
            cnt <= '0;
        end
        else if (tick == 1'b1) begin
            phase <= phase + 2'd1;
            cnt <= '0;
        end
        else if (stretch == 1'b0)
            cnt <= cnt + 16'd1;
    end

    logic cmd_stop;
    logic cmd_write;
    logic cmd_byte;
    logic [3:0] bit_cnt;
    logic state_end;
    logic byte_end;
    logic cmd_end;
    assign state_end = tick && (phase == 2'd3);
    assign byte_end = state_end && (state == BYTE) && (bit_cnt == 4'd8);
    assign cmd_end = ((state == START) && state_end && !cmd_byte && !cmd_stop) || (byte_end && !cmd_stop) || ((state == STOP) && state_end);
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            state <= IDLE;
            cmd_stop <= 1'b0;
            cmd_write <= 1'b0;
            cmd_byte <= 1'b0;
            bit_cnt <= '0;
        end
        else begin
            case (state)
                IDLE: begin
                    if (cmd_wr == 1'b1) begin
                        cmd_stop <= wdata_i[1];
                        cmd_write <= wdata_i[2];
                        cmd_byte <= wdata_i[2] || wdata_i[3];
                        bit_cnt <= '0;
                        if (wdata_i[0] == 1'b1)
                            state <= START;
                        else if ((wdata_i[2] || wdata_i[3]) == 1'b1)
                            state <= BYTE;
                        else
                            state <= STOP;
                    end
                end
                START: begin
                    if (state_end == 1'b1) begin
                        if (cmd_byte == 1'b1)
                            state <= BYTE;
                        else if (cmd_stop == 1'b1)
                            state <= STOP;
                        else
                            state <= IDLE;
                    end
                end
                BYTE: begin
                    if (byte_end == 1'b1) begin
                        if (cmd_stop == 1'b1)
                            state <= STOP;
                        else
                            state <= IDLE;
                    end
                    else if (state_end == 1'b1)
                        bit_cnt <= bit_cnt + 4'd1;
                end
                STOP: begin
                    if (state_end == 1'b1)
                        state <= IDLE;
                end
            endcase
        end
    end

    logic [8:0] tx_shift;
    logic [8:0] rx_shift;
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            tx_shift <= '1;
            rx_shift <= '0;
        end
        else if (cmd_wr == 1'b1) begin
            if (wdata_i[2] == 1'b1)
                tx_shift <= {tx_data, 1'b1};
            else
                tx_shift <= {8'hFF, wdata_i[4]}; 
        end
        else if (state == BYTE) begin
            if ((tick == 1'b1) && (phase == 2'd1))
                rx_shift <= {rx_shift[7:0], sda_sync2};
            if (state_end == 1'b1)
                tx_shift <= {tx_shift[7:0], 1'b1};
        end
    end

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            scl_oe_o <= 1'b0;
            sda_oe_o <= 1'b0;
        end
        else begin
            case (state)
                START: begin 
                    case (phase)
                        2'd0: sda_oe_o <= 1'b0;
                        2'd1: scl_oe_o <= 1'b0;
                        2'd2: sda_oe_o <= 1'b1;
                        2'd3: scl_oe_o <= 1'b1;
                    endcase
                end
                BYTE: begin 
                    case (phase)
                        2'd0: sda_oe_o <= !tx_shift[8];
                        2'd1: scl_oe_o <= 1'b0;
                        2'd2: scl_oe_o <= 1'b0;
                        2'd3: scl_oe_o <= 1'b1;
                    endcase
                end
                STOP: begin 
                    case (phase)
                        2'd0: sda_oe_o <= 1'b1;
                        2'd1: scl_oe_o <= 1'b0;
                        2'd2: sda_oe_o <= 1'b0;
                        2'd3: sda_oe_o <= 1'b0;
                    endcase
                end
                default: begin
                end
            endcase
        end
    end

    logic [7:0] rx_data;
    logic nack;
    logic done; 
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            rx_data <= '0;
            nack <= 1'b0;
            done <= 1'b0;
        end
        else begin
            if (byte_end == 1'b1) begin
                if (cmd_write == 1'b1)
                    nack <= rx_shift[0];
                else
                    rx_data <= rx_shift[8:1];
            end

            if (done_clear == 1'b1)
                done <= 1'b0;
            if (cmd_end == 1'b1) 
                done <= 1'b1;
        end
    end

    always_comb begin
        rdata_o = '0;
        case (offset)
            DATA_ADDR:
                rdata_o[7:0] = rx_data;
            STATUS_ADDR:
                rdata_o[2:0] = {done, nack, busy};
            IE_ADDR:
                rdata_o[0] = ie;
            DIV_ADDR:
                rdata_o[15:0] = div;
            default: begin
            end
        endcase
    end

    assign irq_o = done && ie;

    assign rvalid_o = req_i;
    assign err_o = 1'b0;

endmodule

