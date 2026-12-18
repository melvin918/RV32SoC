`include "defines.v"

module csr (
    input logic clk_i,
    input logic rst_i,

    input logic [`CSR_ADDR_WIDTH-1:0] raddr_i,
    output logic [`DATA_WIDTH-1:0] rdata_o,

    input logic we_i,
    input logic [`CSR_ADDR_WIDTH-1:0] waddr_i,
    input logic [`DATA_WIDTH-1:0] wdata_i,

    input logic instret_incr_i

);

    localparam logic [`DATA_WIDTH-1:0] MVENDORID = 32'h0;
    localparam logic [`DATA_WIDTH-1:0] MARCHID = 32'd22;
    localparam logic [`DATA_WIDTH-1:0] MIMPID = 32'h0;
    localparam logic [`DATA_WIDTH-1:0] MHARTID = 32'h0;

    logic [1:0] mxl;
    logic [25:0] mextensions;
    logic [`RDATA_WIDTH-1:0] misa;
    assign mxl = 2'b01;
    assign mextensions = 26'b00000000000001000100000000;
    assign misa = {mxl, 4'b0, mextensions};

    logic [`RDATA_WIDTH*2-1:0] mcycle;
    logic [`RDATA_WIDTH*2-1:0] minstret;

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1)
            mcycle <= '0;
        else
            mcycle <= mcycle + 64'd1;
    end

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1)
            minstret <= '0;
        else begin
            if (instret_incr_i)
                minstret <= minstret + 64'd1;
        end
    end

    logic [`DATA_WIDTH-1:0] mstatus;
    logic [`DATA_WIDTH-1:0] mie;
    logic [`DATA_WIDTH-1:0] mtvec;
    logic [`DATA_WIDTH-1:0] mscratch;
    logic [`DATA_WIDTH-1:0] mepc;
    logic [`DATA_WIDTH-1:0] mcause;
    logic [`DATA_WIDTH-1:0] mtval;
    logic [`DATA_WIDTH-1:0] mip;

    logic wr_ok;

    always_comb begin
        case (waddr_i)
            `CSR_MSTATUS_ADDR, `CSR_MIE_ADDR:
                wr_ok = we_i;
            `CSR_MTVEC_ADDR: 
                wr_ok = we_i;
            `CSR_MSCRATCH_ADDR:
                wr_ok = we_i;
            `CSR_MEPC_ADDR: 
                wr_ok = we_i;
            `CSR_MCAUSE_ADDR:
                wr_ok = we_i;
            `CSR_MTVAL_ADDR: 
                wr_ok = we_i;
            `CSR_MIP_ADDR:
                wr_ok = we_i;

            default:
                wr_ok = 1'b0;        

        endcase
    end

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            mstatus <= `ZERO;
            mie <= `ZERO;
            mtvec <= `ZERO;
            mscratch <= `ZERO;
            mepc <= `ZERO;
            mcause <= `ZERO;
            mtval <= `ZERO;
            mip <= `ZERO;
        end
        else if (wr_ok) begin
            case (waddr_i)
                `CSR_MSTATUS_ADDR:
                    mstatus <= wdata_i;
                `CSR_MIE_ADDR:
                    mie <= wdata_i;
                `CSR_MTVEC_ADDR:
                    mtvec <= wdata_i;
                `CSR_MSCRATCH_ADDR:
                    mscratch <= wdata_i;
                `CSR_MEPC_ADDR:
                    mepc <= wdata_i;
                `CSR_MCAUSE_ADDR:
                    mcause <= wdata_i;
                `CSR_MTVAL_ADDR:
                    mtval <= wdata_i;
                `CSR_MIP_ADDR:
                    mip <= wdata_i;
                default: begin
                end 
            endcase
        end
    end

    always_comb begin
        if ((wr_ok == 1'b1) && (waddr_i == raddr_i))
            rdata_o = wdata_i;                       
        else begin
            case (raddr_i)
                `CSR_MVENDORID_ADDR: 
                    rdata_o = MVENDORID;
                `CSR_MARCHID_ADDR:
                    rdata_o = MARCHID;
                `CSR_MIMPID_ADDR:
                    rdata_o = MIMPID;
                `CSR_MHARTID_ADDR:
                    rdata_o = MHARTID;
                `CSR_MISA_ADDR:
                    rdata_o = misa;

                `CSR_MCYCLE_ADDR, `CSR_CYCLE_ADDR:
                    rdata_o = mcycle[31:0];
                `CSR_MCYCLEH_ADDR, `CSR_CYCLEH_ADDR:
                    rdata_o = mcycle[63:32];
                `CSR_MINSTRET_ADDR:
                    rdata_o = minstret[31:0];
                `CSR_MINSTRETH_ADDR:
                    rdata_o = minstret[63:32];

                `CSR_MSTATUS_ADDR:   
                    rdata_o = mstatus;
                `CSR_MIE_ADDR:       
                    rdata_o = mie;
                `CSR_MTVEC_ADDR:     
                    rdata_o = mtvec;
                `CSR_MSCRATCH_ADDR:  
                    rdata_o = mscratch;
                `CSR_MEPC_ADDR:      
                    rdata_o = mepc;
                `CSR_MCAUSE_ADDR:    
                   rdata_o = mcause;
                `CSR_MTVAL_ADDR:     
                    rdata_o = mtval;
                `CSR_MIP_ADDR:       
                    rdata_o = mip;

                default:             
                    rdata_o = `ZERO;
            endcase
        end
    end

endmodule

