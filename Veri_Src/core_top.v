`include "defines.v"

module core_top #(
    parameter REBOOT_ADDR = 32'h0000_0000      //first pc after reset
)(

    input wire clk_i,
    input wire rst_i,

    //interrupt lines (level)
    input wire irq_timer_i,
    input wire irq_software_i,
    input wire irq_external_i,

    input wire [`DATA_WIDTH-1:0] instr_rdata_i,
    input wire instr_stall_i,      //instr_rdata_i is not ready

    output reg instr_ce_o,
    output reg [`ADDR_WIDTH-1:0] instr_addr_o,
    output wire instr_kill_o,      //pc changes in this clk (jump or trap): this fetch is not needed
    output wire icache_inval_o,    //fence.i in EXE

    input wire [`DATA_WIDTH-1:0] data_rdata_i,
    input wire data_err_i,
    input wire data_stall_i,       //load / store in MEM is not finished

    output wire dcache_clean_o,    //fence.i in EXE: write dirty lines back
    input wire dcache_clean_done_i,

    output wire data_req_o,
    output wire data_we_o,
    output wire [`DATA_WIDTH/8-1:0] data_be_o,
    output wire [`ADDR_WIDTH-1:0] data_addr_o,
    output wire [`DATA_WIDTH-1:0] data_wdata_o
);

    wire[`ADDR_WIDTH-1:0] cpu_pc_wire;
    wire cpu_ce_wire;

    //if to if_id_reg
    wire[`DATA_WIDTH-1:0] rom_inst_wire;
    wire[`DATA_WIDTH-1:0] if_id_wire;

    //if_id_reg & id 
    wire[`ADDR_WIDTH-1:0] if_id_inst_addr_o;
    wire[`DATA_WIDTH-1:0] if_id_inst_o;

    //id to regfileS
    wire[`RADDR_WIDTH-1:0] id_reg1_raddr_o;
    wire[`RADDR_WIDTH-1:0] id_reg2_raddr_o;
    wire id_reg1_re_o;
    wire id_reg2_re_o;

    //regfile to id
    wire[`DATA_WIDTH-1:0] id_reg1_data_o;
    wire[`DATA_WIDTH-1:0] id_reg2_data_o;

    //id to id_exe_reg
    wire[`DATA_WIDTH-1:0] id_inst_o;
    wire[`ADDR_WIDTH-1:0] id_inst_addr_o;
    wire[`RDATA_WIDTH-1:0] id_op1_o;
    wire[`RDATA_WIDTH-1:0] id_op2_o;
    wire id_reg_we_o;
    wire[`RADDR_WIDTH-1:0] id_reg_waddr_o;

    ////id_exe_reg to exe
    wire[`DATA_WIDTH-1:0] id_exe_op1_o;
    wire[`DATA_WIDTH-1:0] id_exe_op2_o;
    wire id_exe_reg_we_o;
    wire[`RADDR_WIDTH-1:0] id_exe_reg_waddr_o;
    wire[`DATA_WIDTH-1:0] id_exe_inst_o;
    wire[`ADDR_WIDTH-1:0] id_exe_inst_addr_o;

    //exe
    wire[`RADDR_WIDTH-1:0] exe_reg_waddr_o;
    wire exe_reg_we_o;
    wire[`RDATA_WIDTH-1:0] exe_reg_wdata_o;

    //exe_mem_reg
    wire[`RADDR_WIDTH-1:0] exe_mem_reg_waddr_o;
    wire exe_mem_reg_we_o;
    wire[`RDATA_WIDTH-1:0] exe_mem_reg_wdata_o;

    //mem
    wire[`RADDR_WIDTH-1:0] mem_reg_waddr_o;
    wire mem_reg_we_o;
    wire[`RDATA_WIDTH-1:0] mem_reg_wdata_o;

    //mem_wb_reg
    wire[`RADDR_WIDTH-1:0] mem_wb_reg_waddr_o;
    wire mem_wb_reg_we_o;
    wire[`RDATA_WIDTH-1:0] mem_wb_reg_wdata_o;

    wire [5:0] ctrl_stall_o;
    wire ctrl_flush_jump_o;
    wire [`ADDR_WIDTH-1:0] ctrl_new_pc_o;
    
    wire id_stall_o;
    wire exe_stall_o;
    wire exe_jump_en_o;
    wire [`ADDR_WIDTH-1:0] exe_jump_addr_o;

    //branch prediction: predicted in IF, travels with the inst, checked in EXE
    wire bp_pred_taken;
    wire [`ADDR_WIDTH-1:0] bp_pred_target;
    wire if_id_pred_taken_o;
    wire [`ADDR_WIDTH-1:0] if_id_pred_target_o;
    wire id_exe_pred_taken_o;
    wire [`ADDR_WIDTH-1:0] id_exe_pred_target_o;
    wire exe_redirect_en_o;
    wire [`ADDR_WIDTH-1:0] exe_redirect_addr_o;
    wire exe_bp_upd_en_o;

    wire mem_mem_req_o;
    wire mem_mem_we_o;
    wire [`ADDR_WIDTH-1:0] mem_mem_addr_o;
    wire [`DATA_WIDTH-1:0] mem_mem_data_o;
    wire [`DATA_WIDTH-1:0] ram_data_o;

    //id_exe_reg to id (load-use hazard)
    wire id_exe_inst_is_load_o;
    wire [`RADDR_WIDTH-1:0] id_exe_rd_o;

    //exe to exe_mem_reg (memory access)
    wire exe_mem_we_o;
    wire [`ADDR_WIDTH-1:0] exe_mem_addr_o;
    wire [`DATA_WIDTH-1:0] exe_mem_data_o;
    wire [3:0] exe_mem_op_o;

    //exe_mem_reg to mem (memory access)
    wire exe_mem_mem_we_o;
    wire [`ADDR_WIDTH-1:0] exe_mem_mem_addr_o;
    wire [`DATA_WIDTH-1:0] exe_mem_mem_data_o;
    wire [3:0] exe_mem_mem_op_o;

    //id to id_exe_reg (csr)
    wire id_csr_we_o;
    wire [`CSR_ADDR_WIDTH-1:0] id_csr_addr_o;

    //id_exe_reg to exe (csr)
    wire id_exe_csr_we_o;
    wire [`CSR_ADDR_WIDTH-1:0] id_exe_csr_addr_o;

    //exe to csr (csr read)
    wire [`CSR_ADDR_WIDTH-1:0] exe_csr_raddr_o;
    wire [`DATA_WIDTH-1:0] csr_rdata_o;

    //exe to exe_mem_reg (csr)
    wire exe_csr_we_o;
    wire [`CSR_ADDR_WIDTH-1:0] exe_csr_waddr_o;
    wire [`DATA_WIDTH-1:0] exe_csr_wdata_o;

    //exe_mem_reg to mem (csr)
    wire exe_mem_csr_we_o;
    wire [`CSR_ADDR_WIDTH-1:0] exe_mem_csr_waddr_o;
    wire [`DATA_WIDTH-1:0] exe_mem_csr_wdata_o;

    //mem to mem_wb_reg (csr)
    wire mem_csr_we_o;
    wire [`CSR_ADDR_WIDTH-1:0] mem_csr_waddr_o;
    wire [`DATA_WIDTH-1:0] mem_csr_wdata_o;

    //mem_wb_reg to csr (csr write)
    wire mem_wb_csr_we_o;
    wire [`CSR_ADDR_WIDTH-1:0] mem_wb_csr_waddr_o;
    wire [`DATA_WIDTH-1:0] mem_wb_csr_wdata_o;

    //csr MEM->EXE forwarding (WB->EXE is bypassed inside csr.v)
    //csr_legalize is shared with csr.v: read-only csr (mip, marchid..) never forwarded,
    //and fixed bits (mstatus.MPP, mepc[1:0]..) are already applied to the forwarded value
    wire exe_mem_csr_writable;
    wire [`DATA_WIDTH-1:0] exe_mem_csr_wdata_legal;
    csr_legalize csr_legalize_mem0(
        .addr_i(exe_mem_csr_waddr_o),
        .wdata_i(exe_mem_csr_wdata_o),
        .exists_o(),
        .writable_o(exe_mem_csr_writable),
        .wdata_o(exe_mem_csr_wdata_legal)
    );

    //cycle / instret (0xCxx) are read-only copies of mcycle / minstret (0xBxx)
    wire [`CSR_ADDR_WIDTH-1:0] csr_raddr_real;
    assign csr_raddr_real = (exe_csr_raddr_o[11:8] == 4'hC) ? {4'hB, exe_csr_raddr_o[7:0]} : exe_csr_raddr_o;

    wire [`DATA_WIDTH-1:0] csr_rdata_fwd;
    assign csr_rdata_fwd = ((exe_mem_csr_we_o == `WRITE_EN) && (exe_mem_csr_writable == 1'b1) && (exe_mem_csr_waddr_o == csr_raddr_real)) ? exe_mem_csr_wdata_legal : csr_rdata_o;

    //trap info: id -> id_exe_reg -> exe -> exe_mem_reg -> mem
    wire [`DATA_WIDTH-1:0] id_exception_o;
    wire [`DATA_WIDTH-1:0] id_exception_val_o;
    wire [`DATA_WIDTH-1:0] id_exe_exception_o;
    wire [`DATA_WIDTH-1:0] id_exe_exception_val_o;
    wire [`ADDR_WIDTH-1:0] exe_inst_addr_o;
    wire [`DATA_WIDTH-1:0] exe_exception_o;
    wire [`DATA_WIDTH-1:0] exe_exception_val_o;
    wire [`ADDR_WIDTH-1:0] exe_mem_inst_addr_o;
    wire [`DATA_WIDTH-1:0] exe_mem_exception_o;
    wire [`DATA_WIDTH-1:0] exe_mem_exception_val_o;

    //mem to interrupt_ctrl
    wire [`ADDR_WIDTH-1:0] mem_inst_addr_o;
    wire [`DATA_WIDTH-1:0] mem_exception_o;
    wire [`DATA_WIDTH-1:0] mem_exception_val_o;
    wire mem_inst_valid_o;

    //csr to interrupt_ctrl
    wire csr_mstatus_mie_o;
    wire csr_irq_external_pending_o;
    wire csr_irq_software_pending_o;
    wire csr_irq_timer_pending_o;
    wire [`DATA_WIDTH-1:0] csr_mtvec_o;
    wire [`ADDR_WIDTH-1:0] csr_mepc_o;

    //interrupt_ctrl to csr
    wire int_trap_enter_o;
    wire int_trap_return_o;
    wire [`ADDR_WIDTH-1:0] int_epc_o;
    wire int_interrupt_type_o;
    wire [3:0] int_cause_o;
    wire [`DATA_WIDTH-1:0] int_mtval_o;

    //interrupt_ctrl to pipe_ctrl
    wire int_flush_o;
    wire [`ADDR_WIDTH-1:0] int_new_pc_o;

    //inst valid (instret): IF valid = cpu_ce, bubble/flush clear it, stall holds it
    wire if_id_inst_valid_o;
    wire id_exe_inst_valid_o;
    wire exe_mem_inst_valid_o;
    wire mem_wb_inst_valid_o;

    //retire once: if mem_wb_reg is held, the same inst stays in WB, count only on its last cycle
    wire wb_hold;
    wire wb_retire;
    assign wb_hold = (ctrl_stall_o[4] == `STOP) && (ctrl_stall_o[5] == `STOP);
    assign wb_retire = (mem_wb_inst_valid_o == 1'b1) && (wb_hold == 1'b0);

    //inst in MEM counts too when EXE reads minstret (unless it writes minstret itself)
    wire mem_writes_minstret;
    wire mem_instret_incr;
    assign mem_writes_minstret = (exe_mem_csr_we_o == `WRITE_EN) && ((exe_mem_csr_waddr_o == `CSR_MINSTRET_ADDR) || (exe_mem_csr_waddr_o == `CSR_MINSTRETH_ADDR));
    assign mem_instret_incr = (mem_inst_valid_o == 1'b1) && (mem_writes_minstret == 1'b0);

    assign instr_ce_o = cpu_ce_wire;
    assign instr_addr_o = cpu_pc_wire;
    assign instr_kill_o = (exe_redirect_en_o == 1'b1) || (int_flush_o == 1'b1);
    //fence.i runs as jal x0,+4. In EXE every older store is in MEM or done, so the refetch sees it
    assign icache_inval_o = (id_exe_inst_valid_o == 1'b1) && (id_exe_inst_o == `JAL_NEXT);
    //fence.i stays in EXE until the dcache has written every dirty line back
    wire fence_i_wait;
    assign dcache_clean_o = (icache_inval_o == 1'b1) && (int_flush_o == 1'b0);
    assign fence_i_wait = (icache_inval_o == 1'b1) && (dcache_clean_done_i == 1'b0);
    //no request for a killed inst: reading a device may have side effects
    assign data_req_o = (mem_mem_req_o == 1'b1) && (int_trap_enter_o == 1'b0);
    assign data_be_o = 4'hF;
    assign rom_inst_wire = instr_rdata_i;
    //only req is gated by the trap (devices write on req && we); gating we too makes a loop
    //with the boot rom: we -> err -> trap -> we
    assign data_we_o = (mem_mem_we_o == `WRITE_EN);
    assign data_addr_o = mem_mem_addr_o;   
    assign data_wdata_o = mem_mem_data_o;
    assign ram_data_o = data_rdata_i;


    if_stage #(
        .REBOOT_ADDR(REBOOT_ADDR)
    ) if_stage0(
        .clk_i(clk_i),
        .rst_i(rst_i),
        .inst_i(rom_inst_wire),

        .stall_i(ctrl_stall_o),           
        .flush_jump_i(ctrl_flush_jump_o), 
        .new_pc_i(ctrl_new_pc_o),    

        //from branch_predict
        .pred_taken_i(bp_pred_taken),
        .pred_target_i(bp_pred_target),

        .pc_o(cpu_pc_wire),
        .ce_o(cpu_ce_wire),
        .inst_o(if_id_wire)
    );

    branch_predict branch_predict0(
        .clk_i(clk_i),
        .rst_i(rst_i),

        //predict (IF)
        .pc_i(cpu_pc_wire),
        .pred_taken_o(bp_pred_taken),
        .pred_target_o(bp_pred_target),

        //update (EXE), not for an inst killed by a trap, only once if EXE is held
        .upd_en_i((exe_bp_upd_en_o == 1'b1) && (int_flush_o == 1'b0) && (ctrl_stall_o[3] == `NOSTOP)),
        .upd_pc_i(id_exe_inst_addr_o),
        .upd_taken_i(exe_jump_en_o),
        .upd_target_i(exe_jump_addr_o)
    );

    pipe_ctrl pipe_ctrl0(
        .rst_i(rst_i),
        .stall_if_i(instr_stall_i), 
        .stall_mem_i(data_stall_i),
        .stall_id_i(id_stall_o), 
        .stall_exe_i((exe_stall_o == 1'b1) || (fence_i_wait == 1'b1)),
        .jump_en_i(exe_redirect_en_o),
        .jump_addr_i(exe_redirect_addr_o),
        .trap_flush_i(int_flush_o),
        .trap_new_pc_i(int_new_pc_o),
        .stall_o(ctrl_stall_o),
        .flush_jump_o(ctrl_flush_jump_o),
        .new_pc_o(ctrl_new_pc_o)
    );

    //IF_ID
    if_id_reg if_id_reg0(
        .clk_i(clk_i),
        .rst_i(rst_i),

        .stall_i(ctrl_stall_o), 
        .flush_jump_i(ctrl_flush_jump_o),

        //from if
        .inst_i(if_id_wire),
        .inst_addr_i(cpu_pc_wire),
        .inst_valid_i(cpu_ce_wire),
        .pred_taken_i(bp_pred_taken),
        .pred_target_i(bp_pred_target),

        //to id
        .inst_o(if_id_inst_o),
        .inst_addr_o(if_id_inst_addr_o),
        .inst_valid_o(if_id_inst_valid_o),
        .pred_taken_o(if_id_pred_taken_o),
        .pred_target_o(if_id_pred_target_o)
    );

    //ID
    id id0(
        .rst_i(rst_i),

        //from if_id_reg
        .inst_i(if_id_inst_o),
        .inst_addr_i(if_id_inst_addr_o),

        //from regfile
        .reg1_rdata_i(id_reg1_data_o),
        .reg2_rdata_i(id_reg2_data_o),

        //from id_exe_reg
        .exe_rd_i(id_exe_rd_o),
        .pre_inst_is_load_i(id_exe_inst_is_load_o),

        //from exe (forwarding)
        .exe_reg_we_i(exe_reg_we_o),
        .exe_reg_waddr_i(exe_reg_waddr_o),
        .exe_reg_wdata_i(exe_reg_wdata_o),

        //from mem (forwarding)
        .mem_reg_we_i(mem_reg_we_o),
        .mem_reg_waddr_i(mem_reg_waddr_o),
        .mem_reg_wdata_i(mem_reg_wdata_o),

        //to regfile
        .reg1_re_o(id_reg1_re_o),
        .reg2_re_o(id_reg2_re_o),
        .reg1_raddr_o(id_reg1_raddr_o),
        .reg2_raddr_o(id_reg2_raddr_o),

        //to id_exe_reg
        .inst_o(id_inst_o),
        .inst_addr_o(id_inst_addr_o),
        .op1_o(id_op1_o),
        .op2_o(id_op2_o),
        .reg_we_o(id_reg_we_o),
        .reg_waddr_o(id_reg_waddr_o),

        .csr_we_o(id_csr_we_o),
        .csr_addr_o(id_csr_addr_o),

        .exception_o(id_exception_o),
        .exception_val_o(id_exception_val_o),

        .stall_o(id_stall_o)
    );

    //regfile
    regfile regfile0(
        .rst_i(rst_i),
        .clk_i(clk_i),

        //from wb
        .waddr_i(mem_wb_reg_waddr_o),
        .we_i(mem_wb_reg_we_o),
        .wdata_i(mem_wb_reg_wdata_o),

        //from id
        .re1_i(id_reg1_re_o),          
        .re2_i(id_reg2_re_o), 
        .rs1addr_i(id_reg1_raddr_o),   
        .rs2addr_i(id_reg2_raddr_o),   

        //to id
        .rs1data_o(id_reg1_data_o),    
        .rs2data_o(id_reg2_data_o)     
    );

    //ID_EXE
    id_exe_reg id_exe_reg0(
        .clk_i(clk_i),
        .rst_i(rst_i),

        .stall_i(ctrl_stall_o), 
        .flush_jump_i(ctrl_flush_jump_o),

        .inst_is_load_o(id_exe_inst_is_load_o),
        .rd_o(id_exe_rd_o),

        //from id
        .inst_i(id_inst_o),
        .inst_addr_i(id_inst_addr_o),
        .op1_i(id_op1_o),  
        .op2_i(id_op2_o),  
        .reg_we_i(id_reg_we_o),
        .reg_waddr_i(id_reg_waddr_o),

        .csr_we_i(id_csr_we_o),
        .csr_addr_i(id_csr_addr_o),

        .exception_i(id_exception_o),
        .exception_val_i(id_exception_val_o),

        .inst_valid_i(if_id_inst_valid_o),
        .pred_taken_i(if_id_pred_taken_o),
        .pred_target_i(if_id_pred_target_o),

        //to exe
        .inst_o(id_exe_inst_o),
        .inst_addr_o(id_exe_inst_addr_o),
        .op1_o(id_exe_op1_o),
        .op2_o(id_exe_op2_o),
        .reg_we_o(id_exe_reg_we_o),
        .reg_waddr_o(id_exe_reg_waddr_o),

        .csr_we_o(id_exe_csr_we_o),
        .csr_addr_o(id_exe_csr_addr_o),

        .exception_o(id_exe_exception_o),
        .exception_val_o(id_exe_exception_val_o),

        .inst_valid_o(id_exe_inst_valid_o),
        .pred_taken_o(id_exe_pred_taken_o),
        .pred_target_o(id_exe_pred_target_o)
    );

    //EXE
    exe exe0(
        .rst_i(rst_i),

        //from id_exe_reg
        .inst_i(id_exe_inst_o),
        .inst_addr_i(id_exe_inst_addr_o),
        .op1_i(id_exe_op1_o),  
        .op2_i(id_exe_op2_o),  
        .reg_we_i(id_exe_reg_we_o),
        .reg_waddr_i(id_exe_reg_waddr_o),

        .csr_we_i(id_exe_csr_we_o),
        .csr_addr_i(id_exe_csr_addr_o),

        .exception_i(id_exe_exception_o),
        .exception_val_i(id_exe_exception_val_o),
        .pred_taken_i(id_exe_pred_taken_o),
        .pred_target_i(id_exe_pred_target_o),

        //from csr (after MEM->EXE forwarding)
        .csr_rdata_i(csr_rdata_fwd),

        //to exe_mem_reg
        .reg_we_o(exe_reg_we_o),
        .reg_waddr_o(exe_reg_waddr_o),
        .reg_wdata_o(exe_reg_wdata_o),

        .mem_we_o(exe_mem_we_o),
        .mem_addr_o(exe_mem_addr_o),
        .mem_data_o(exe_mem_data_o),
        .mem_op_o(exe_mem_op_o),

        //to csr
        .csr_raddr_o(exe_csr_raddr_o),

        //to exe_mem_reg (csr)
        .csr_we_o(exe_csr_we_o),
        .csr_waddr_o(exe_csr_waddr_o),
        .csr_wdata_o(exe_csr_wdata_o),

        //to exe_mem_reg (trap info)
        .inst_addr_o(exe_inst_addr_o),
        .exception_o(exe_exception_o),
        .exception_val_o(exe_exception_val_o),

        .jump_addr_o(exe_jump_addr_o),
        .jump_en_o(exe_jump_en_o),
        .redirect_en_o(exe_redirect_en_o),
        .redirect_addr_o(exe_redirect_addr_o),
        .bp_upd_en_o(exe_bp_upd_en_o),
        .stall_o(exe_stall_o)
    );

    exe_mem_reg exe_mem_reg0(
        .clk_i(clk_i),
        .rst_i(rst_i),

        //from exe
        .reg_we_i(exe_reg_we_o),
        .reg_waddr_i(exe_reg_waddr_o),
        .reg_wdata_i(exe_reg_wdata_o),

        .mem_we_i(exe_mem_we_o),
        .mem_addr_i(exe_mem_addr_o),
        .mem_data_i(exe_mem_data_o),
        .mem_op_i(exe_mem_op_o),

        .csr_we_i(exe_csr_we_o),
        .csr_waddr_i(exe_csr_waddr_o),
        .csr_wdata_i(exe_csr_wdata_o),

        .inst_addr_i(exe_inst_addr_o),
        .exception_i(exe_exception_o),
        .exception_val_i(exe_exception_val_o),

        .inst_valid_i(id_exe_inst_valid_o),

        //from pipe_ctrl
        .stall_i(ctrl_stall_o),

        //from interrupt_ctrl
        .flush_i(int_flush_o),

        //to mem
        .reg_we_o(exe_mem_reg_we_o),
        .reg_waddr_o(exe_mem_reg_waddr_o),
        .reg_wdata_o(exe_mem_reg_wdata_o),

        .mem_we_o(exe_mem_mem_we_o),
        .mem_addr_o(exe_mem_mem_addr_o),
        .mem_data_o(exe_mem_mem_data_o),
        .mem_op_o(exe_mem_mem_op_o),

        .csr_we_o(exe_mem_csr_we_o),
        .csr_waddr_o(exe_mem_csr_waddr_o),
        .csr_wdata_o(exe_mem_csr_wdata_o),

        .inst_addr_o(exe_mem_inst_addr_o),
        .exception_o(exe_mem_exception_o),
        .exception_val_o(exe_mem_exception_val_o),

        .inst_valid_o(exe_mem_inst_valid_o)
    );

    mem mem0(
        .rst_i(rst_i),

        //from exe_mem_reg
        .reg_we_i(exe_mem_reg_we_o),
        .reg_waddr_i(exe_mem_reg_waddr_o),
        .reg_wdata_i(exe_mem_reg_wdata_o),

        .mem_we_i(exe_mem_mem_we_o),
        .mem_addr_i(exe_mem_mem_addr_o),
        .mem_data_i(exe_mem_mem_data_o),
        .mem_op_i(exe_mem_mem_op_o),

        .csr_we_i(exe_mem_csr_we_o),
        .csr_waddr_i(exe_mem_csr_waddr_o),
        .csr_wdata_i(exe_mem_csr_wdata_o),

        .inst_addr_i(exe_mem_inst_addr_o),
        .exception_i(exe_mem_exception_o),
        .exception_val_i(exe_mem_exception_val_o),
        .inst_valid_i(exe_mem_inst_valid_o),

        //from ram
        .ram_data_i(ram_data_o),
        .ram_err_i(data_err_i),

        //to mem_wb_reg
        .reg_we_o(mem_reg_we_o),
        .reg_waddr_o(mem_reg_waddr_o),
        .reg_wdata_o(mem_reg_wdata_o),

        .csr_we_o(mem_csr_we_o),
        .csr_waddr_o(mem_csr_waddr_o),
        .csr_wdata_o(mem_csr_wdata_o),

        //to ram
        .mem_req_o(mem_mem_req_o),
        .mem_we_o(mem_mem_we_o),
        .mem_addr_o(mem_mem_addr_o),
        .mem_data_o(mem_mem_data_o),

        //to interrupt_ctrl
        .inst_addr_o(mem_inst_addr_o),
        .exception_o(mem_exception_o),
        .exception_val_o(mem_exception_val_o),
        .inst_valid_o(mem_inst_valid_o)
    );

    mem_wb_reg mem_wb_reg0(
        .clk_i(clk_i),
        .rst_i(rst_i),

        //from mem
        .reg_we_i(mem_reg_we_o),
        .reg_waddr_i(mem_reg_waddr_o),
        .reg_wdata_i(mem_reg_wdata_o),

        .csr_we_i(mem_csr_we_o),
        .csr_waddr_i(mem_csr_waddr_o),
        .csr_wdata_i(mem_csr_wdata_o),

        .inst_valid_i(exe_mem_inst_valid_o),

        //from pipe_ctrl
        .stall_i(ctrl_stall_o),

        //from interrupt_ctrl
        .flush_i(int_trap_enter_o),

        //to regfile (wb)
        .reg_we_o(mem_wb_reg_we_o),
        .reg_waddr_o(mem_wb_reg_waddr_o),
        .reg_wdata_o(mem_wb_reg_wdata_o),

        //to csr (wb)
        .csr_we_o(mem_wb_csr_we_o),
        .csr_waddr_o(mem_wb_csr_waddr_o),
        .csr_wdata_o(mem_wb_csr_wdata_o),

        .inst_valid_o(mem_wb_inst_valid_o)
    );

    //CSR
    csr csr0(
        .clk_i(clk_i),
        .rst_i(rst_i),

        //from exe (read)
        .raddr_i(exe_csr_raddr_o),

        //to exe (read)
        .rdata_o(csr_rdata_o),

        //from mem_wb_reg (wb)
        .we_i(mem_wb_csr_we_o),
        .waddr_i(mem_wb_csr_waddr_o),
        .wdata_i(mem_wb_csr_wdata_o),

        //instret (valid inst leaving wb)
        .instret_incr_i(wb_retire),
        .mem_instret_incr_i(mem_instret_incr),

        //interrupt lines
        .irq_timer_i(irq_timer_i),
        .irq_software_i(irq_software_i),
        .irq_external_i(irq_external_i),

        //from interrupt_ctrl
        .trap_enter_i(int_trap_enter_o),
        .trap_return_i(int_trap_return_o),
        .epc_i(int_epc_o),
        .interrupt_type_i(int_interrupt_type_o),
        .cause_i(int_cause_o),
        .mtval_i(int_mtval_o),

        //to interrupt_ctrl
        .mstatus_mie_o(csr_mstatus_mie_o),
        .irq_external_pending_o(csr_irq_external_pending_o),
        .irq_software_pending_o(csr_irq_software_pending_o),
        .irq_timer_pending_o(csr_irq_timer_pending_o),
        .mtvec_o(csr_mtvec_o),
        .mepc_o(csr_mepc_o)
    );

    //interrupt_ctrl
    interrupt_ctrl interrupt_ctrl0(
        //from mem
        .inst_valid_i(mem_inst_valid_o),
        .inst_addr_i(mem_inst_addr_o),
        .exception_i(mem_exception_o),
        .exception_val_i(mem_exception_val_o),

        //from csr
        .mstatus_mie_i(csr_mstatus_mie_o),
        .irq_external_pending_i(csr_irq_external_pending_o),
        .irq_software_pending_i(csr_irq_software_pending_o),
        .irq_timer_pending_i(csr_irq_timer_pending_o),
        .mtvec_i(csr_mtvec_o),
        .mepc_i(csr_mepc_o),

        //to csr
        .trap_enter_o(int_trap_enter_o),
        .trap_return_o(int_trap_return_o),
        .epc_o(int_epc_o),
        .interrupt_type_o(int_interrupt_type_o),
        .cause_o(int_cause_o),
        .mtval_o(int_mtval_o),

        //to pipe_ctrl
        .flush_o(int_flush_o),
        .new_pc_o(int_new_pc_o)
    );

endmodule
