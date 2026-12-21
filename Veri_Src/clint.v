`include "defines.v"

module clint (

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

    output logic timer_irq_o,
    output logic software_irq_o
);

    localparam logic [15:0] MSIP_ADDR = 16'h0000;
    localparam logic [15:0] MTIMECMP_LO = 16'h4000;
    localparam logic [15:0] MTIMECMP_HI = 16'h4004;
    localparam logic [15:0] MTIME_LO = 16'hBFF8;
    localparam logic [15:0] MTIME_HI = 16'hBFFC;

    logic [15:0] offset;
    logic wr_en;

    logic msip;
    logic [63:0] mtime;
    logic [63:0] mtimecmp;

    assign offset = {addr_i[15:2], 2'b00};
    assign wr_en = req_i && we_i;

    // msip
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) 
            msip <= 1'b0;
        else if (wr_en == 1'b1 && (offset == MSIP_ADDR))
            msip <= wdata_i[0];
    end

    // mtimecmp
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) 
            mtimecmp <= '0;
        else if (wr_en == 1'b1 && (offset == MTIMECMP_LO))
            mtimecmp[31:0] <= wdata_i;
        else if (wr_en == 1'b1 && (offset == MTIMECMP_HI))
            mtimecmp[63:32] <= wdata_i;
    end

    // mtime
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) 
            mtime <= '0;
        else if (wr_en == 1'b1 && (offset == MTIME_LO))
            mtime[31:0] <= wdata_i;
        else if (wr_en == 1'b1 && (offset == MTIME_HI))
            mtime[63:32] <= wdata_i;
        else
            mtime <= mtime + 64'd1;
    end

    always_comb begin
        rdata_o = '0;
        case (offset)
            MSIP_ADDR:
                rdata_o = {31'b0, msip};
            MTIMECMP_LO:
                rdata_o = mtimecmp[31:0];
            MTIMECMP_HI:
                rdata_o = mtimecmp[63:32];
            MTIME_LO:
                rdata_o = mtime[31:0];
            MTIME_HI:
                rdata_o = mtime[63:32];
            
            default: begin
                rdata_o = '0;
            end
        endcase
    end

    assign timer_irq_o = (mtime >= mtimecmp) && (|mtimecmp);
    assign software_irq_o = msip;

    assign rvalid_o = req_i;
    assign err_o = 1'b0;

endmodule

