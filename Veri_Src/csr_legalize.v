`include "defines.v"

module csr_legalize (
    input logic [`CSR_ADDR_WIDTH-1:0] addr_i,
    input logic [`DATA_WIDTH-1:0] wdata_i,

    output logic exists_o,                       // 0 = no such csr -> illegal inst
    output logic writable_o,
    output logic [`DATA_WIDTH-1:0] wdata_o
);

    always_comb begin
        case (addr_i)
            `CSR_MVENDORID_ADDR, `CSR_MARCHID_ADDR, `CSR_MIMPID_ADDR, `CSR_MHARTID_ADDR,
            `CSR_MSTATUS_ADDR, `CSR_MISA_ADDR, `CSR_MIE_ADDR, `CSR_MTVEC_ADDR,
            `CSR_MSCRATCH_ADDR, `CSR_MEPC_ADDR, `CSR_MCAUSE_ADDR, `CSR_MTVAL_ADDR, `CSR_MIP_ADDR,
            `CSR_MCYCLE_ADDR, `CSR_MCYCLEH_ADDR, `CSR_CYCLE_ADDR, `CSR_CYCLEH_ADDR,
            `CSR_MINSTRET_ADDR, `CSR_MINSTRETH_ADDR, `CSR_INSTRET_ADDR, `CSR_INSTRETH_ADDR:
                exists_o = 1'b1;
            default:
                exists_o = 1'b0;
        endcase
    end

    always_comb begin
        writable_o = 1'b1;
        wdata_o = wdata_i;

        case (addr_i)
            // MPP = 2'b11 (M-mode), MPIE = b7, MIE = b3
            `CSR_MSTATUS_ADDR:
                wdata_o = {19'b0, 2'b11, 3'b0, wdata_i[7], 3'b0, wdata_i[3], 3'b0};
            // MEIE = b11, MTIE = b7, MSIE = b3
            `CSR_MIE_ADDR:
                wdata_o = {20'b0, wdata_i[11], 3'b0, wdata_i[7], 3'b0, wdata_i[3], 3'b0};
            // 4-byte aligned (mtvec[1:0] = 00 : direct mode only)
            `CSR_MEPC_ADDR, `CSR_MTVEC_ADDR:
                wdata_o = {wdata_i[31:2], 2'b00};
            `CSR_MSCRATCH_ADDR, `CSR_MCAUSE_ADDR, `CSR_MTVAL_ADDR,
            `CSR_MCYCLE_ADDR, `CSR_MCYCLEH_ADDR, `CSR_MINSTRET_ADDR, `CSR_MINSTRETH_ADDR:
                wdata_o = wdata_i;

            // mip, id registers, misa, cycle / instret (user copies) : read only
            default:
                writable_o = 1'b0;
        endcase
    end

endmodule
