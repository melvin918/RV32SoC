`include "defines.v"

module csr (
    input logic clk_i,
    input logic rst_i,

    input logic [`CSR_ADDR_WIDTH-1:0] raddr_i,
    output logic [`DATA_WIDTH-1:0] rdata_o,

    input logic we_i,
    input logic [`CSR_ADDR_WIDTH-1:0] waddr_i,
    input logic [`DATA_WIDTH-1:0] wdata_i,

    input logic instret_incr_i,                  // the inst in WB retires
    input logic mem_instret_incr_i,              // the inst in MEM will retire next

    // interrupt lines (level) from CLINT / PLIC
    input logic irq_timer_i,
    input logic irq_software_i,
    input logic irq_external_i,

    // from interrupt_ctrl : one-cycle commands
    input logic trap_enter_i,                  
    input logic trap_return_i,                  
    input logic [`ADDR_WIDTH-1:0] epc_i,
    input logic interrupt_type_i,                // 1 = interrupt, 0 = exception
    input logic [3:0] cause_i,
    input logic [`DATA_WIDTH-1:0] mtval_i,

    // to interrupt_ctrl : values after the CSR write that is in WB now
    output logic mstatus_mie_o,
    output logic irq_external_pending_o,         // mip & mie, per source
    output logic irq_software_pending_o,
    output logic irq_timer_pending_o,
    output logic [`DATA_WIDTH-1:0] mtvec_o,
    output logic [`ADDR_WIDTH-1:0] mepc_o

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

    logic mstatus_mie;
    logic mstatus_mpie;
    logic [`DATA_WIDTH-1:0] mie;
    logic [`DATA_WIDTH-1:0] mtvec;
    logic [`DATA_WIDTH-1:0] mscratch;
    logic [`DATA_WIDTH-1:0] mepc;
    logic mcause_interrupt_type;                 // bit 31
    logic [26:0] mcause_cause_rem;               // bit 30:4
    logic [3:0] mcause_cause;                    // bit 3:0
    logic [`DATA_WIDTH-1:0] mtval;

    logic writable;
    logic wr_ok;
    logic [`DATA_WIDTH-1:0] wdata_legal;

    csr_legalize csr_legalize0 (
        .addr_i (waddr_i),
        .wdata_i (wdata_i),
        .exists_o (),
        .writable_o (writable),
        .wdata_o (wdata_legal)
    );

    assign wr_ok = we_i && writable;

    // counters after the inst in WB (a csr write replaces the increment)
    logic [`RDATA_WIDTH*2-1:0] mcycle_cur;
    logic [`RDATA_WIDTH*2-1:0] minstret_cur;
    logic [`RDATA_WIDTH*2-1:0] minstret_rd;

    always_comb begin
        mcycle_cur = mcycle;
        minstret_cur = minstret + {63'd0, instret_incr_i};

        if (wr_ok) begin
            case (waddr_i)
                `CSR_MCYCLE_ADDR:
                    mcycle_cur[31:0] = wdata_legal;
                `CSR_MCYCLEH_ADDR:
                    mcycle_cur[63:32] = wdata_legal;
                `CSR_MINSTRET_ADDR:
                    minstret_cur = {minstret[63:32], wdata_legal};
                `CSR_MINSTRETH_ADDR:
                    minstret_cur = {wdata_legal, minstret[31:0]};
                default: begin
                end
            endcase
        end
    end

    // csrr in EXE must also count the older inst that is still in MEM
    assign minstret_rd = minstret_cur + {63'd0, mem_instret_incr_i};

    logic mcycle_we;
    assign mcycle_we = wr_ok && ((waddr_i == `CSR_MCYCLE_ADDR) || (waddr_i == `CSR_MCYCLEH_ADDR));

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            mcycle <= '0;
            minstret <= '0;
        end
        else begin
            mcycle <= mcycle_we ? mcycle_cur : (mcycle + 64'd1);
            minstret <= minstret_cur;
        end
    end

    // The inst in WB is older than in EXE / MEM, so csr reads and trap
    // decisions must already see its write (WB bypass)
    logic [`DATA_WIDTH-1:0] mstatus_cur;
    logic [`DATA_WIDTH-1:0] mie_cur;
    logic [`DATA_WIDTH-1:0] mtvec_cur;
    logic [`DATA_WIDTH-1:0] mscratch_cur;
    logic [`DATA_WIDTH-1:0] mepc_cur;
    logic [`DATA_WIDTH-1:0] mcause_cur;
    logic [`DATA_WIDTH-1:0] mtval_cur;
    logic [`DATA_WIDTH-1:0] mip;

    always_comb begin
        mstatus_cur = {19'b0, 2'b11, 3'b0, mstatus_mpie, 3'b0, mstatus_mie, 3'b0};
        mie_cur = mie;
        mtvec_cur = mtvec;
        mscratch_cur = mscratch;
        mepc_cur = mepc;
        mcause_cur = {mcause_interrupt_type, mcause_cause_rem, mcause_cause};
        mtval_cur = mtval;

        if (wr_ok) begin
            case (waddr_i)
                `CSR_MSTATUS_ADDR:
                    mstatus_cur = wdata_legal;
                `CSR_MIE_ADDR:
                    mie_cur = wdata_legal;
                `CSR_MTVEC_ADDR:
                    mtvec_cur = wdata_legal;
                `CSR_MSCRATCH_ADDR:
                    mscratch_cur = wdata_legal;
                `CSR_MEPC_ADDR:
                    mepc_cur = wdata_legal;
                `CSR_MCAUSE_ADDR:
                    mcause_cur = wdata_legal;
                `CSR_MTVAL_ADDR:
                    mtval_cur = wdata_legal;
                default: begin
                end
            endcase
        end
    end

    // mip only mirrors the interrupt lines (read-only for software)
    assign mip = {20'b0, irq_external_i, 3'b0, irq_timer_i, 3'b0, irq_software_i, 3'b0};

    // applied on top of the *_cur values.
    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            mstatus_mie <= 1'b0;
            mstatus_mpie <= 1'b0;
        end
        else if (trap_enter_i) begin
            mstatus_mie <= 1'b0;
            mstatus_mpie <= mstatus_cur[3];
        end
        else if (trap_return_i) begin
            mstatus_mie <= mstatus_cur[7];
            mstatus_mpie <= 1'b1;
        end
        else begin
            mstatus_mie <= mstatus_cur[3];
            mstatus_mpie <= mstatus_cur[7];
        end
    end

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            mepc <= `ZERO;
            mcause_interrupt_type <= 1'b0;
            mcause_cause_rem <= '0;
            mcause_cause <= '0;
            mtval <= `ZERO;
        end
        else if (trap_enter_i) begin
            mepc <= {epc_i[31:2], 2'b00};
            mcause_interrupt_type <= interrupt_type_i;
            mcause_cause_rem <= '0;
            mcause_cause <= cause_i;
            mtval <= mtval_i;
        end
        else begin
            mepc <= mepc_cur;
            {mcause_interrupt_type, mcause_cause_rem, mcause_cause} <= mcause_cur;
            mtval <= mtval_cur;
        end
    end

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            mie <= `ZERO;
            mtvec <= `ZERO;
            mscratch <= `ZERO;
        end
        else begin
            mie <= mie_cur;
            mtvec <= mtvec_cur;
            mscratch <= mscratch_cur;
        end
    end

    assign mstatus_mie_o = mstatus_cur[3];
    assign irq_external_pending_o = mip[11] & mie_cur[11];
    assign irq_timer_pending_o = mip[7] & mie_cur[7];
    assign irq_software_pending_o = mip[3] & mie_cur[3];
    assign mtvec_o = mtvec_cur;
    assign mepc_o = mepc_cur;

    always_comb begin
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
                rdata_o = mcycle_cur[31:0];
            `CSR_MCYCLEH_ADDR, `CSR_CYCLEH_ADDR:
                rdata_o = mcycle_cur[63:32];
            `CSR_MINSTRET_ADDR, `CSR_INSTRET_ADDR:
                rdata_o = minstret_rd[31:0];
            `CSR_MINSTRETH_ADDR, `CSR_INSTRETH_ADDR:
                rdata_o = minstret_rd[63:32];

            `CSR_MSTATUS_ADDR:   
                rdata_o = mstatus_cur;
            `CSR_MIE_ADDR:       
                rdata_o = mie_cur;
            `CSR_MTVEC_ADDR:     
                rdata_o = mtvec_cur;
            `CSR_MSCRATCH_ADDR:  
                rdata_o = mscratch_cur;
            `CSR_MEPC_ADDR:      
                rdata_o = mepc_cur;
            `CSR_MCAUSE_ADDR:    
               rdata_o = mcause_cur;
            `CSR_MTVAL_ADDR:     
                rdata_o = mtval_cur;
            `CSR_MIP_ADDR:       
                rdata_o = mip;

            default:             
                rdata_o = `ZERO;
        endcase
    end

endmodule

