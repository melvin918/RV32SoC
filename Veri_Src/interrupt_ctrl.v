`include "defines.v"

module interrupt_ctrl (

    // from mem : the inst in MEM right now
    input logic inst_valid_i,
    input logic [`ADDR_WIDTH-1:0] inst_addr_i,
    input logic [`DATA_WIDTH-1:0] exception_i,       // one bit per event, see `EXC_*
    input logic [`DATA_WIDTH-1:0] exception_val_i,   // goes to mtval

    // from csr
    input logic mstatus_mie_i,
    input logic irq_external_pending_i,
    input logic irq_software_pending_i,
    input logic irq_timer_pending_i,
    input logic [`DATA_WIDTH-1:0] mtvec_i,
    input logic [`ADDR_WIDTH-1:0] mepc_i,

    // to csr
    output logic trap_enter_o,
    output logic trap_return_o,
    output logic [`ADDR_WIDTH-1:0] epc_o,
    output logic interrupt_type_o,
    output logic [3:0] cause_o,
    output logic [`DATA_WIDTH-1:0] mtval_o,

    // to pipe_ctrl
    output logic flush_o,
    output logic [`ADDR_WIDTH-1:0] new_pc_o

);
    
    localparam logic [3:0] CAUSE_SOFTWARE_IRQ = 4'd3;
    localparam logic [3:0] CAUSE_TIMER_IRQ = 4'd7;
    localparam logic [3:0] CAUSE_EXTERNAL_IRQ = 4'd11;
    localparam logic [3:0] CAUSE_INST_MISALIGN = 4'd0;
    localparam logic [3:0] CAUSE_INST_FAULT = 4'd1;
    localparam logic [3:0] CAUSE_ILLEGAL = 4'd2;
    localparam logic [3:0] CAUSE_EBREAK = 4'd3;
    localparam logic [3:0] CAUSE_LOAD_MISALIGN = 4'd4;
    localparam logic [3:0] CAUSE_LOAD_FAULT = 4'd5;
    localparam logic [3:0] CAUSE_STORE_MISALIGN = 4'd6;
    localparam logic [3:0] CAUSE_STORE_FAULT = 4'd7;
    localparam logic [3:0] CAUSE_ECALL_M = 4'd11;

    logic except_mret;
    logic except_any;
    assign except_mret = inst_valid_i && exception_i[`EXC_MRET];
    // every bit except mret means trap
    assign except_any = inst_valid_i && (|exception_i[`EXC_STORE_FAULT:`EXC_ECALL]);

    logic irq_pending;
    logic irq_taken;
    logic trap_happened;
    assign irq_pending = irq_external_pending_i || irq_software_pending_i || irq_timer_pending_i;
    assign irq_taken = irq_pending && mstatus_mie_i && inst_valid_i;
    assign trap_happened = irq_taken || except_any;

    assign trap_enter_o = trap_happened;
    assign trap_return_o = except_mret && !trap_happened;

    assign epc_o = inst_addr_i;
    assign mtval_o = irq_taken ? `ZERO : exception_val_i;

    always_comb begin
        interrupt_type_o = 1'b0;
        cause_o = 4'd0;

        if (irq_taken) begin
            interrupt_type_o = 1'b1;
            if (irq_external_pending_i)
                cause_o = CAUSE_EXTERNAL_IRQ;
            else if (irq_software_pending_i)
                cause_o = CAUSE_SOFTWARE_IRQ;
            else
                cause_o = CAUSE_TIMER_IRQ;
        end
        else if (except_any) begin
            if (exception_i[`EXC_INST_FAULT])
                cause_o = CAUSE_INST_FAULT;
            else if (exception_i[`EXC_ILLEGAL])
                cause_o = CAUSE_ILLEGAL;
            else if (exception_i[`EXC_INST_MISALIGN])
                cause_o = CAUSE_INST_MISALIGN;
            else if (exception_i[`EXC_ECALL])
                cause_o = CAUSE_ECALL_M;
            else if (exception_i[`EXC_EBREAK])
                cause_o = CAUSE_EBREAK;
            else if (exception_i[`EXC_LOAD_MISALIGN])
                cause_o = CAUSE_LOAD_MISALIGN;
            else if (exception_i[`EXC_LOAD_FAULT])
                cause_o = CAUSE_LOAD_FAULT;
            else if (exception_i[`EXC_STORE_MISALIGN])
                cause_o = CAUSE_STORE_MISALIGN;
            else
                cause_o = CAUSE_STORE_FAULT;
        end
    end

    always_comb begin
        flush_o = 1'b0;
        new_pc_o = `ZERO;

        if (trap_enter_o) begin
            flush_o = 1'b1;
            new_pc_o = {mtvec_i[31:2], 2'b00};
        end
        else if (trap_return_o) begin
            flush_o = 1'b1;
            new_pc_o = mepc_i;
        end

    end

endmodule

